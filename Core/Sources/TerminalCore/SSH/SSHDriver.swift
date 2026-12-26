import Foundation
import NIOCore
import NIOPosix
import NIOSSH

/// One login over the network. Lives on one event loop and is only ever touched there.
final class SSHDriver {
    struct Settings: Sendable {
        var server: Server
        var credentials: Credentials
        var knownHosts: any KnownHosts
        var keepAlive: KeepAlive?
        var ask: SSHConnection.Ask?
        /// Only find out whether the server lets us in. No shell is opened.
        var onlyLogin = false
        var connectTimeout: Duration = .seconds(12)
        /// How long the server may be silent during the login. Some look up names first or slow down after a wrong password.
        var loginTimeout: Duration = .seconds(30)
    }

    private enum Phase {
        case idle, connecting, greeting, loggingIn, opening, open, over
    }

    private let settings: Settings
    private let queue: EventQueue
    private let loop: any EventLoop
    private var phase = Phase.idle
    private var size = TerminalSize(columns: 80, rows: 24)

    private var channel: (any Channel)?
    private var ssh: NIOSSHHandler?
    private var wire: Wire?
    private var shell: (any Channel)?

    private var plan: LoginPlan
    /// What the server said to the last try.
    private var lastFailure: LoginFailure?
    private var offer: EventLoopPromise<NIOSSHUserAuthenticationOffer?>?
    private var offeredPasswordInteractively = false

    private var acceptedKey: HostKey?
    private var question: HostKeyQuestion?
    private var keyVerdict: EventLoopPromise<Void>?

    /// Typed before the shell was there, or while the keys were being renewed.
    private var heldInput: [UInt8] = []
    private var sizeSent: TerminalSize?
    private var isReadingPaused = false

    private var loginClock: Scheduled<Void>?
    private var keepAliveClock: Scheduled<Void>?
    private var lastHeard = NIODeadline.distantPast
    private var lastMessage = NIODeadline.distantPast
    private var silentChecks = 0
    /// A question is on the screen. People may take their time.
    private var waitsForPerson = false

    private var exitStatus: Int?

    /// What the server printed for a question of our own, or why it did not.
    enum Reply: Sendable {
        case text([UInt8])
        /// It stopped in the middle, and only the beginning is there.
        case cut([UInt8])
        case notAllowed
        case noAnswer
    }

    /// Questions that wait until the keys have been renewed.
    private var laterQuestions: [(command: String, most: Int, answer: (Reply) -> Void)] = []

    init(settings: Settings, queue: EventQueue, loop: any EventLoop) {
        self.settings = settings
        self.queue = queue
        self.loop = loop
        switch settings.credentials {
        case .password: plan = LoginPlan(hasKey: false, hasPassword: true)
        case .key(_, let password): plan = LoginPlan(hasKey: true, hasPassword: password != nil)
        }
    }

    private var password: String? {
        switch settings.credentials {
        case .password(let password): password
        case .key(_, let password): password
        }
    }

    /// For the queue, which must not keep the driver alive.
    private final class Weak {
        weak var driver: SSHDriver?
        init(_ driver: SSHDriver) { self.driver = driver }
    }

    /// For work that comes back from somewhere else.
    private var sendable: NIOLoopBound<SSHDriver> { NIOLoopBound(self, eventLoop: loop) }

    // MARK: From the app

    func start(size: TerminalSize) {
        guard phase == .idle else { return }
        phase = .connecting
        self.size = size.sane
        queue.push(.connecting)
        let me = NIOLoopBound(Weak(self), eventLoop: loop)
        queue.onRoom { me.eventLoop.execute { me.value.driver?.readOn() } }
        connect()
    }

    func send(_ bytes: [UInt8]) {
        guard phase != .over, !bytes.isEmpty else { return }
        heldInput.append(contentsOf: bytes)
        sendHeldInput()
    }

    func resize(_ size: TerminalSize) {
        self.size = size.sane
        sendSize()
    }

    func answer(_ answered: HostKeyQuestion, trust: Bool) {
        let isCurrent = question?.id == answered.id
        if isCurrent {
            question = nil
            waitsForPerson = false
        }
        guard trust else {
            if isCurrent { finish(answered.isChanged ? .hostKeyChanged : .hostKeyNotTrusted) }
            return
        }
        watchLogin()
        // First remember, then go on: the next connection must not ask again. Also if the server lost patience
        // in the meantime and this connection is already over.
        let (hosts, me) = (settings.knownHosts, sendable)
        Task {
            await hosts.remember(answered.key, host: answered.host, port: answered.port)
            if isCurrent { me.eventLoop.execute { me.value.accept(answered.key) } }
        }
    }

    private func accept(_ key: HostKey) {
        guard phase != .over, let verdict = keyVerdict else { return }
        keyVerdict = nil
        acceptedKey = key
        verdict.succeed(())
    }

    func close() { finish(.closed) }

    /// Asks the server for a sign of life right now.
    func check(within limit: Duration) {
        guard phase == .open, let wire else { return }
        let asked = NIODeadline.now()
        wire.sendKeepAlive()
        loop.assumeIsolated().scheduleTask(in: TimeAmount(limit)) { [weak self] in
            guard let self, self.phase == .open, self.lastHeard < asked else { return }
            self.finish(.lost)
        }
    }

    /// What protects this connection. nil until somebody is logged in.
    var facts: ConnectionFacts? {
        guard phase == .open, let acceptedKey, let agreement = wire?.agreement else { return nil }
        let usesKey = if case .key = settings.credentials { true } else { false }
        return ConnectionFacts(
            keyExchange: agreement.keyExchange, cipher: agreement.cipher, hostKey: acceptedKey, usesKey: usesKey)
    }

    /// Runs one command next to the terminal, in a second channel of the same login, and tells what it printed.
    /// `most`: of more bytes than this only the end is kept.
    func ask(_ command: String, most: Int, _ answer: @escaping (Reply) -> Void) {
        guard phase == .open, let ssh, let channel, let wire else { return answer(.noAnswer) }
        // What is sent while the keys are being renewed gets lost, see `Wire`.
        guard !wire.isRenewingKeys else {
            laterQuestions.append((command, most, answer))
            return
        }
        let promise = channel.eventLoop.makePromise(of: (any Channel).self)
        promise.futureResult.assumeIsolated().whenComplete { [weak self] result in
            guard case .failure = result else { return }
            // The server lets nobody have a second channel, or the connection is gone.
            answer(self?.phase == .open ? .notAllowed : .noAnswer)
        }
        open(promise, on: ssh) { Probe(command, most: most, answer) }
    }

    // MARK: The end

    private func finish(_ reason: CloseReason) {
        guard phase != .over else { return }
        phase = .over
        loginClock?.cancel()
        keepAliveClock?.cancel()
        heldInput = []
        queue.push(.closed(reason))
        let unasked = laterQuestions
        laterQuestions = []
        for question in unasked { question.answer(.noAnswer) }
        // Whatever somebody waits for has to get an answer.
        let (offer, verdict) = (offer, keyVerdict)
        self.offer = nil
        keyVerdict = nil
        offer?.succeed(nil)
        verdict?.fail(ChannelError.eof)
        if let channel, channel.isActive {
            wire?.sendGoodbye()
            channel.close(promise: nil)
        }
        channel = nil
        shell = nil
        ssh = nil
        wire = nil
    }

    /// The network connection is gone, and nobody said why.
    private func connectionIsGone() {
        guard phase != .over else { return }
        if let exitStatus { return finish(.ended(status: exitStatus)) }
        if let goodbye = wire?.goodbye { return finish(.closedByServer(goodbye)) }
        switch phase {
        case .open: finish(.lost)
        case .greeting where wire?.isSSH == false:
            let words = (wire?.firstWords ?? "").harmless().trimmingCharacters(in: .whitespacesAndNewlines)
            // OpenSSH says these two before its greeting when it is too busy or has locked us out.
            let isSSH = words.hasPrefix("Not allowed at this time") || words.hasPrefix("Exceeded MaxStartups")
            finish(isSSH || wire?.receivedAnything != true ? .closedByServer(words) : .notSSH)
        default: finish(.closedByServer(""))
        }
    }

    /// The library found something wrong. After that it does not go on.
    fileprivate func failed(_ error: any Error, on failing: any Channel) {
        // Of several addresses only one wins. What happens to the others does not matter.
        guard phase != .over, let channel, channel === failing else { return }
        if let error = error as? NIOSSHError {
            switch error.type {
            case .keyExchangeNegotiationFailure, .invalidHostKeyForKeyExchange, .unknownPublicKey, .unknownSignature:
                return finish(.unsupported)
            case .unsupportedVersion: return finish(.unsupported)
            default: break
            }
        }
        switch phase {
        case .open:
            finish(exitStatus.map { .ended(status: $0) } ?? .lost)
        case .greeting where wire?.isSSH == false: finish(.notSSH)
        default: finish(wire?.goodbye.map { .closedByServer($0) } ?? .closedByServer(""))
        }
    }

    // MARK: Connecting

    private func connect() {
        let host = settings.server.host.trimmingCharacters(in: .whitespaces)
        let isSane = !host.isEmpty && host.utf8.count < 256 && !host.unicodeScalars.contains { $0.value <= 0x20 }
        guard isSane, (1...65535).contains(settings.server.port) else { return finish(.unknownAddress) }

        let me = sendable
        let bootstrap = ClientBootstrap(group: loop)
            .connectTimeout(TimeAmount(settings.connectTimeout))
            .channelOption(.tcpOption(.tcp_nodelay), value: 1)
            .channelInitializer { channel in
                channel.eventLoop.makeCompletedFuture { try me.value.prepare(channel) }
            }
        bootstrap.connect(host: host, port: settings.server.port).assumeIsolated().whenComplete { [weak self] result in
            guard let self, self.phase == .connecting else {
                // Closed by the person while still connecting.
                if case .success(let channel) = result { channel.close(promise: nil) }
                return
            }
            switch result {
            case .failure(let error): self.finish(ConnectFailure.reason(for: error))
            case .success(let channel): self.connected(channel)
            }
        }
    }

    /// Several addresses may be tried at the same time, so nothing of this is kept before one has won.
    private func prepare(_ channel: any Channel) throws {
        let wire = Wire()
        var configuration = SSHClientConfiguration(
            userAuthDelegate: Delegate(self), serverAuthDelegate: Delegate(self),
            transportProtectionSchemes: TappedCipher.all)
        // The server may be ahead of us by 64 of these. With the usual size that would be 8 MB of output
        // that still arrives after Ctrl+C; so it is 2 MB, as in OpenSSH.
        configuration.maximumPacketSize = Wire.largestMessage
        let ssh = NIOSSHHandler(
            role: .client(configuration), allocator: channel.allocator, inboundChildChannelInitializer: nil)
        try channel.pipeline.syncOperations.addHandlers(wire, ssh, Tail(self))
    }

    private func connected(_ channel: any Channel) {
        do {
            wire = try channel.pipeline.syncOperations.handler(type: Wire.self)
            ssh = try channel.pipeline.syncOperations.handler(type: NIOSSHHandler.self)
        } catch {
            channel.close(promise: nil)
            return connectionIsGone()
        }
        self.channel = channel
        wire?.observer = self
        phase = .greeting
        watchLogin()
        channel.closeFuture.assumeIsolated().whenComplete { [weak self] _ in self?.connectionIsGone() }
    }

    private func watchLogin() {
        loginClock?.cancel()
        guard !waitsForPerson else { return }
        switch phase {
        case .greeting, .loggingIn, .opening: break
        default: return
        }
        loginClock = loop.assumeIsolated().scheduleTask(in: TimeAmount(settings.loginTimeout)) { [weak self] in
            guard let self else { return }
            // It took the call but does not talk: some other kind of service, or a dead machine behind a firewall.
            self.finish(self.phase == .greeting && self.wire?.isSSH == false ? .notSSH : .noAnswer)
        }
    }

    // MARK: Who is the server?

    fileprivate func validate(_ hostKey: NIOSSHPublicKey, _ verdict: EventLoopPromise<Void>) {
        let parts = String(openSSHPublicKey: hostKey).split(separator: " ")
        guard phase != .over, parts.count >= 2 else { return verdict.fail(ChannelError.eof) }
        let key = HostKey(algorithm: String(parts[0]), base64: String(parts[1]))
        if let acceptedKey {
            // The keys are being renewed. It has to be the same server as before.
            if acceptedKey == key { return verdict.succeed(()) }
            finish(.hostKeyChanged)
            return verdict.fail(ChannelError.eof)
        }
        keyVerdict = verdict
        let (host, port, hosts, me) = (settings.server.host, settings.server.port, settings.knownHosts, sendable)
        Task {
            let known = await hosts.key(host: host, port: port)
            me.eventLoop.execute { me.value.compare(key, with: known) }
        }
    }

    private func compare(_ key: HostKey, with known: HostKey?) {
        guard phase != .over, keyVerdict != nil else { return }
        if known == key { return accept(key) }
        let question = HostKeyQuestion(
            host: settings.server.host, port: settings.server.port, key: key,
            kind: known.map { .changed(old: $0) } ?? .new)
        self.question = question
        waitsForPerson = true
        loginClock?.cancel()
        queue.push(.hostKey(question))
    }

    // MARK: Who are we?

    fileprivate func nextOffer(_ promise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>) {
        guard phase != .over else { return promise.succeed(nil) }
        phase = .loggingIn
        offer = promise
        let failure = lastFailure
        lastFailure = nil
        propose(plan.next(after: failure))
    }

    private func propose(_ step: LoginPlan.Step) {
        guard let promise = offer else { return }
        let how: NIOSSHUserAuthenticationOffer.Offer
        switch step {
        case .giveUp(let reason): return finish(reason)
        case .ask: how = .none
        case .password: how = .password(.init(password: password ?? ""))
        case .key:
            guard case .key(let key, _) = settings.credentials else { return finish(.keyNotAccepted) }
            how = .privateKey(.init(privateKey: NIOSSHPrivateKey(ed25519Key: key.key)))
        case .interactive:
            offeredPasswordInteractively = false
            wire?.sendsInteractiveRequest = true
            how = .none
        }
        offer = nil
        promise.succeed(NIOSSHUserAuthenticationOffer(username: settings.server.username, serviceName: "", offer: how))
    }

    private func answer(_ questions: LoginQuestions) {
        // Often there is nothing to answer, only to say yes to.
        guard !questions.prompts.isEmpty else {
            wire?.answer([])
            return
        }
        if questions.prompts.count == 1, questions.prompts[0].wantsPassword, let password, !plan.passwordIsDone,
            !offeredPasswordInteractively
        {
            offeredPasswordInteractively = true
            wire?.answer([password])
            return
        }
        guard let ask = settings.ask else { return finish(.moreStepsNeeded) }
        waitsForPerson = true
        loginClock?.cancel()
        let (prompts, count, me) = (questions.prompts, questions.prompts.count, sendable)
        Task {
            let answers = await ask(prompts)
            me.eventLoop.execute {
                me.value.waitsForPerson = false
                guard me.value.phase == .loggingIn else { return }
                guard let answers, answers.count == count else { return me.value.finish(.moreStepsNeeded) }
                me.value.watchLogin()
                me.value.wire?.answer(answers)
            }
        }
    }

    // MARK: The terminal

    fileprivate func event(_ event: Any) {
        switch event {
        case let banner as NIOUserAuthBannerEvent:
            var text = banner.message.harmless(limit: 16_000).replacingOccurrences(of: "\n", with: "\r\n")
            if !text.isEmpty, !text.hasSuffix("\r\n") { text += "\r\n" }
            queue.push(.output(Array(text.utf8)))
        case is UserAuthSuccessEvent:
            guard phase == .loggingIn else { return }
            guard !settings.onlyLogin else {
                queue.push(.ready)
                return finish(.closed)
            }
            phase = .opening
            watchLogin()
            if settings.server.keepWorkRunning { askForTmux() } else { openShell(command: nil) }
        default: break
        }
    }

    private func askForTmux() {
        let username = settings.server.username
        openChannel(handler: { [weak self] in Probe(KeepWorkRunning.question, most: 4096) { [weak self] reply in
            guard let self, self.phase == .opening else { return }
            let output =
                switch reply {
                case .text(let bytes), .cut(let bytes): String(decoding: bytes, as: UTF8.self)
                case .notAllowed, .noAnswer: ""
                }
            switch KeepWorkRunning.read(output, username: username) {
            case .tmux(let major, let minor):
                self.openShell(
                    command: KeepWorkRunning.command(
                        session: self.settings.server.sessionName, major: major, minor: minor))
            case .missing(let install):
                let text = KeepWorkRunning.advice(install: install)
                self.queue.push(.output(Array(text.utf8)))
                self.openShell(command: nil)
            case .unknown: self.openShell(command: nil)
            }
        } }) { _ in }
    }

    private func openShell(command: String?) {
        openChannel(handler: { Screen(self, command: command) }) { [weak self] channel in self?.shell = channel }
    }

    private func openChannel(
        handler: @escaping () -> any ChannelHandler, _ opened: @escaping (any Channel) -> Void
    ) {
        guard let ssh, let channel else { return connectionIsGone() }
        let promise = channel.eventLoop.makePromise(of: (any Channel).self)
        promise.futureResult.assumeIsolated().whenComplete { [weak self] result in
            switch result {
            case .success(let channel): opened(channel)
            case .failure: self?.finish(.closedByServer(""))
            }
        }
        open(promise, on: ssh, handler)
    }

    private func open(
        _ promise: EventLoopPromise<any Channel>, on ssh: NIOSSHHandler, _ handler: @escaping () -> any ChannelHandler
    ) {
        ssh.createChannel(promise, channelType: .session) { channel, _ in
            channel.eventLoop.makeCompletedFuture {
                try channel.syncOptions?.setOption(.allowRemoteHalfClosure, value: true)
                try channel.syncOptions?.setOption(.autoRead, value: false)
                try channel.pipeline.syncOperations.addHandler(handler())
            }
        }
    }

    fileprivate var terminal: SSHChannelRequestEvent.PseudoTerminalRequest {
        sizeSent = size
        return .init(
            wantReply: true, term: "xterm-256color", terminalCharacterWidth: size.columns, terminalRowHeight: size.rows,
            terminalPixelWidth: 0, terminalPixelHeight: 0,
            // The delete key sends 0x7F, and a letter may take several bytes (IUTF8, RFC 8160).
            terminalModes: SSHTerminalModes([.VERASE: 0x7F, .init(rawValue: 42): 1]))
    }

    fileprivate func shellIsOpen() {
        guard phase == .opening else { return }
        phase = .open
        loginClock?.cancel()
        queue.push(.ready)
        sendSize()
        sendHeldInput()
        watchForSilence()
    }

    fileprivate func shellRefused() {
        finish(.closedByServer(wire?.goodbye ?? ""))
    }

    fileprivate func received(_ bytes: [UInt8]) {
        guard phase != .over else { return }
        queue.push(.output(bytes))
    }

    fileprivate func exited(_ status: Int) { exitStatus = status }

    fileprivate func shellIsClosed(by error: (any Error)?) {
        guard phase != .over else { return }
        if let exitStatus { return finish(.ended(status: exitStatus)) }
        if wire?.isGone != false || channel?.isActive != true || error != nil || wire?.goodbye != nil {
            return connectionIsGone()
        }
        finish(.ended(status: nil))
    }

    /// Whether the screen can take more. If not, `readOn` is called later.
    fileprivate func wantsMore() -> Bool {
        isReadingPaused = queue.isFull || wire?.isRenewingKeys == true
        return !isReadingPaused
    }

    private func readOn() {
        guard isReadingPaused, wantsMore() else { return }
        shell?.read()
    }

    private var maySend: Bool { phase == .open && wire?.isRenewingKeys == false }

    private func sendHeldInput() {
        guard maySend, !heldInput.isEmpty, let shell else { return }
        let data = SSHChannelData(type: .channel, data: .byteBuffer(ByteBuffer(bytes: heldInput)))
        heldInput = []
        shell.pipeline.syncOperations.writeAndFlush(NIOAny(data), promise: nil)
    }

    private func sendSize() {
        guard maySend, sizeSent != size, let shell else { return }
        sizeSent = size
        shell.triggerUserOutboundEvent(
            SSHChannelRequestEvent.WindowChangeRequest(
                terminalCharacterWidth: size.columns, terminalRowHeight: size.rows, terminalPixelWidth: 0,
                terminalPixelHeight: 0),
            promise: nil)
    }

    // MARK: Is somebody still there?

    private func watchForSilence() {
        guard let keepAlive = settings.keepAlive else { return }
        let asked = NIODeadline.now()
        keepAliveClock = loop.assumeIsolated().scheduleTask(in: TimeAmount(keepAlive.interval)) { [weak self] in
            guard let self, self.phase == .open else { return }
            self.silentChecks = self.lastMessage >= asked ? 0 : self.silentChecks + 1
            guard self.silentChecks <= keepAlive.unanswered else { return self.finish(.lost) }
            self.wire?.sendKeepAlive()
            self.watchForSilence()
        }
    }
}

extension SSHDriver: WireObserver {
    func wireReceivedSomething() {
        lastHeard = .now()
        watchLogin()
    }

    func wireReceivedMessage() { lastMessage = .now() }

    func wire(failedLogin failure: LoginFailure) { lastFailure = failure }

    func wire(asks questions: LoginQuestions) {
        // Not in the middle of the library's work on this message.
        loop.assumeIsolated().execute { [weak self] in
            guard let self, self.phase == .loggingIn else { return }
            self.answer(questions)
        }
    }

    func wireWantsNewPassword() {
        loop.assumeIsolated().execute { [weak self] in self?.finish(.moreStepsNeeded) }
    }

    func wireMaySendAgain() {
        sendSize()
        sendHeldInput()
        let questions = laterQuestions
        laterQuestions = []
        for question in questions { ask(question.command, most: question.most, question.answer) }
        readOn()
    }
}

/// The library asks here. It keeps the object alive for as long as the connection.
private final class Delegate: NIOSSHClientUserAuthenticationDelegate, NIOSSHClientServerAuthenticationDelegate {
    private weak var driver: SSHDriver?

    init(_ driver: SSHDriver) { self.driver = driver }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        guard let driver else { return nextChallengePromise.succeed(nil) }
        driver.nextOffer(nextChallengePromise)
    }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        guard let driver else { return validationCompletePromise.fail(ChannelError.eof) }
        driver.validate(hostKey, validationCompletePromise)
    }
}

/// The last in the line of the connection itself: takes what the library has to say.
private final class Tail: ChannelInboundHandler {
    typealias InboundIn = Any
    private weak var driver: SSHDriver?

    init(_ driver: SSHDriver) { self.driver = driver }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) { driver?.event(event) }

    func errorCaught(context: ChannelHandlerContext, error: any Error) {
        driver?.failed(error, on: context.channel)
        context.close(promise: nil)
    }
}

/// The channel with the terminal.
private final class Screen: ChannelInboundHandler {
    typealias InboundIn = SSHChannelData

    private weak var driver: SSHDriver?
    private let command: String?
    private var waitsFor: [String] = []
    private var error: (any Error)?

    init(_ driver: SSHDriver, command: String?) {
        self.driver = driver
        self.command = command
    }

    func channelActive(context: ChannelHandlerContext) {
        guard let driver else { return context.close(promise: nil) }
        waitsFor = ["terminal", "shell"]
        context.triggerUserOutboundEvent(driver.terminal, promise: nil)
        // Only fills a gap: what the server itself sets for the language wins over these.
        for (name, value) in [("LANG", "C.UTF-8"), ("COLORTERM", "truecolor")] {
            context.triggerUserOutboundEvent(
                SSHChannelRequestEvent.EnvironmentRequest(wantReply: false, name: name, value: value), promise: nil)
        }
        if let command {
            context.triggerUserOutboundEvent(
                SSHChannelRequestEvent.ExecRequest(command: command, wantReply: true), promise: nil)
        } else {
            context.triggerUserOutboundEvent(SSHChannelRequestEvent.ShellRequest(wantReply: true), promise: nil)
        }
        context.read()
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        switch event {
        case is ChannelSuccessEvent, is ChannelFailureEvent:
            guard !waitsFor.isEmpty else { return }
            // Without a terminal the server may still have something to say, so only the shell counts.
            guard waitsFor.removeFirst() == "shell" else { return }
            if event is ChannelSuccessEvent { driver?.shellIsOpen() } else { driver?.shellRefused() }
        case let status as SSHChannelRequestEvent.ExitStatus: driver?.exited(status.exitStatus)
        default: break
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        guard case .byteBuffer(let buffer) = unwrapInboundIn(data).data else { return }
        driver?.received(Array(buffer.readableBytesView))
    }

    func channelReadComplete(context: ChannelHandlerContext) {
        if driver?.wantsMore() == true { context.read() }
    }

    func errorCaught(context: ChannelHandlerContext, error: any Error) { self.error = error }

    func channelInactive(context: ChannelHandlerContext) { driver?.shellIsClosed(by: error) }
}

/// A channel that asks the server one short question.
private final class Probe: ChannelInboundHandler {
    typealias InboundIn = SSHChannelData

    private let command: String
    private let most: Int
    private var done: ((SSHDriver.Reply) -> Void)?
    private var output: [UInt8] = []
    private var isRefused = false
    private var clock: Scheduled<Void>?
    /// Something has come since the clock was looked at last.
    private var isMoving = false
    private var patience = 10

    init(_ command: String, most: Int, _ done: @escaping (SSHDriver.Reply) -> Void) {
        self.command = command
        self.most = most
        self.done = done
    }

    func channelActive(context: ChannelHandlerContext) {
        let request = SSHChannelRequestEvent.ExecRequest(command: command, wantReply: true)
        context.triggerUserOutboundEvent(request, promise: nil)
        wait(.seconds(8), context)
        context.read()
    }

    /// A slow network may take its time, as long as something still comes.
    private func wait(_ time: TimeAmount, _ context: ChannelHandlerContext) {
        clock = context.eventLoop.assumeIsolated().scheduleTask(in: time) { [weak self] in
            guard let self else { return }
            guard isMoving, patience > 0 else { return finish(context, .noAnswer) }
            isMoving = false
            patience -= 1
            wait(.seconds(4), context)
        }
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        // Done when it is closed: some servers allow only one channel at a time.
        if event is ChannelFailureEvent {
            isRefused = true
            context.close(promise: nil)
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let data = unwrapInboundIn(data)
        guard data.type == .channel, case .byteBuffer(let buffer) = data.data else { return }
        isMoving = true
        // Only the end counts, whatever a .bashrc prints before it.
        output.append(contentsOf: buffer.readableBytesView)
        if output.count > most * 2 { output.removeFirst(output.count - most) }
    }

    func channelReadComplete(context: ChannelHandlerContext) { context.read() }

    func channelInactive(context: ChannelHandlerContext) {
        // A moment later, when the server has been told that this channel is closed. Only then a new one is allowed.
        context.eventLoop.assumeIsolated().execute {
            self.finish(context, self.isRefused ? .notAllowed : .text(self.output))
        }
    }

    private func finish(_ context: ChannelHandlerContext, _ reply: SSHDriver.Reply) {
        guard let done else { return }
        self.done = nil
        clock?.cancel()
        context.close(promise: nil)
        if case .noAnswer = reply, !output.isEmpty { done(.cut(output)) } else { done(reply) }
        output = []
    }
}

extension TimeAmount {
    init(_ duration: Duration) {
        let (seconds, atto) = duration.components
        self = .nanoseconds(seconds * 1_000_000_000 + atto / 1_000_000_000)
    }
}
