import NIOCore
import NIOPosix

/// A terminal on a real server.
public final class SSHConnection: TerminalConnection {
    /// Gets the questions of the server that the saved password does not answer (a code from another device, for
    /// example) and returns one answer for each, or nil to stop.
    public typealias Ask = @Sendable ([LoginPrompt]) async -> [String]?

    /// One thread is plenty for the terminals of one person. It never ends, as the app says.
    private static let threads = MultiThreadedEventLoopGroup(numberOfThreads: 1)

    public let events: AsyncStream<ConnectionEvent>
    let queue: EventQueue
    private let settings: SSHDriver.Settings
    let driver: NIOLoopBoundBox<SSHDriver?>

    public convenience init(
        server: Server, credentials: Credentials, knownHosts: any KnownHosts, keepAlive: KeepAlive? = .standard,
        ask: Ask? = nil
    ) {
        self.init(
            SSHDriver.Settings(
                server: server, credentials: credentials, knownHosts: knownHosts, keepAlive: keepAlive, ask: ask))
    }

    init(_ settings: SSHDriver.Settings) {
        self.settings = settings
        queue = EventQueue()
        events = queue.stream
        driver = NIOLoopBoundBox.makeEmptyBox(valueType: SSHDriver.self, eventLoop: Self.threads.next())
    }

    deinit {
        let queue = queue
        driver.eventLoop.execute { [driver] in
            driver.value?.close()
            driver.value = nil
            queue.finish()
        }
    }

    /// A new connection to the same server with the same login, for after `.closed`.
    public func again() -> SSHConnection { SSHConnection(settings) }

    public func start(size: TerminalSize) async {
        driver.eventLoop.execute { [driver, settings, queue] in
            guard driver.value == nil else { return }
            let new = SSHDriver(settings: settings, queue: queue, loop: driver.eventLoop)
            driver.value = new
            new.start(size: size)
        }
    }

    public func send(_ bytes: [UInt8]) async {
        driver.eventLoop.execute { [driver] in driver.value?.send(bytes) }
    }

    public func resize(_ size: TerminalSize) async {
        driver.eventLoop.execute { [driver] in driver.value?.resize(size) }
    }

    public func answer(_ question: HostKeyQuestion, trust: Bool) async {
        driver.eventLoop.execute { [driver] in driver.value?.answer(question, trust: trust) }
    }

    /// Runs one command in a second channel of the same login. `most`: of more bytes than this only the end is kept.
    private func ask(_ command: String, most: Int = 262_144) async -> SSHDriver.Reply {
        await withCheckedContinuation { (continuation: CheckedContinuation<SSHDriver.Reply, Never>) in
            driver.eventLoop.execute { [driver] in
                guard let value = driver.value else { return continuation.resume(returning: .noAnswer) }
                value.ask(command, most: most) { continuation.resume(returning: $0) }
            }
        }
    }

    /// Room for what a .bashrc prints before the history.
    private static let mostHistory = ShellHistory.mostBytes + 16_384

    public func history() async -> HistoryAnswer {
        switch await ask(ShellHistory.question, most: Self.mostHistory) {
        case .text(let bytes): return ShellHistory.read(bytes)
        case .notAllowed: return .notAllowed
        // The newest ones come last, so a part of it would show old ones as if they were new.
        case .cut, .noAnswer: return .noAnswer
        }
    }

    public func typedBefore() async -> [String]? {
        guard case .text(let bytes) = await ask(ShellHistory.question, most: Self.mostHistory) else { return nil }
        return ShellHistory.all(bytes)
    }

    public func sessions(of program: SessionProgram) async -> [RunningSession]? {
        guard case .text(let bytes) = await ask(program.question) else { return nil }
        return program.read(bytes)
    }

    public func surroundings() async -> Surroundings {
        guard case .text(let bytes) = await ask(Surroundings.question) else { return .unknown }
        let found = Surroundings.read(bytes)
        guard found == .tmux, let client = Surroundings.tmuxTerminal(bytes), case .text(let panes) = await ask(TmuxPane.question),
            let pane = TmuxPane.read(panes, client: client)
        else { return found }
        let inside = Surroundings.read(bytes, pane: pane)
        return inside == .unknown ? .tmux : inside
    }

    public func fit(_ screen: SharedScreen) async -> FitAnswer {
        guard screen.canBeTold, case .text(let bytes) = await ask(screen.fitCommand) else { return .cannot }
        return screen.read(bytes)
    }

    public func giveSizeBack(_ screen: SharedScreen) async {
        guard let command = screen.giveBackCommand else { return }
        _ = await ask(command)
    }

    public func facts() async -> ConnectionFacts? {
        await withCheckedContinuation { continuation in
            driver.eventLoop.execute { [driver] in continuation.resume(returning: driver.value?.facts) }
        }
    }

    // MARK: A key instead of the password

    public enum KeyAnswer: Sendable, Equatable {
        /// The key stands in the file on the server.
        case ready
        /// The file cannot be written.
        case failed
        /// The server runs no commands for us, or the connection is gone.
        case noAnswer
    }

    /// Adds the public half of a key to `~/.ssh/authorized_keys`. What stands there already stays as it is.
    public func authorize(_ key: SSHPrivateKey) async -> KeyAnswer {
        guard let command = AuthorizedKeys.command(adding: key.publicLine), case .text(let bytes) = await ask(command) else { return .noAnswer }
        switch AuthorizedKeys.read(bytes) {
        case .added, .wasThere: return .ready
        case .failed: return .failed
        case nil: return .noAnswer
        }
    }

    /// Logs in with a key once and goes away again, without opening a terminal. nil: it works. The server has to be the
    /// one that is known already.
    public static func problem(with key: SSHPrivateKey, at server: Server, knownHosts: any KnownHosts) async -> CloseReason? {
        let connection = SSHConnection(
            SSHDriver.Settings(server: server, credentials: .key(key), knownHosts: knownHosts, keepAlive: nil, onlyLogin: true))
        await connection.start(size: TerminalSize(columns: 80, rows: 24))
        var isIn = false
        for await event in connection.events {
            switch event {
            case .ready: isIn = true
            case .hostKey(let question): await connection.answer(question, trust: false)
            case .closed(let reason): return isIn ? nil : reason
            case .connecting, .output: break
            }
        }
        return isIn ? nil : .closed
    }

    public func close() async {
        driver.eventLoop.execute { [driver, queue] in
            guard let value = driver.value else { return queue.push(.closed(.closed)) }
            value.close()
        }
    }

    /// For the moment when the app comes back to the front: asks the server for a sign of life now, and closes with
    /// `.lost` if none comes in time. Without this a dead connection is only noticed after the keep alive packets.
    public func check(within limit: Duration = .seconds(4)) async {
        driver.eventLoop.execute { [driver] in driver.value?.check(within: limit) }
    }
}

/// Whoever looks at it with a mirror sees nothing of the login, and does not walk through a network that is running.
extension SSHConnection: CustomReflectable {
    public var customMirror: Mirror { Mirror(self, children: []) }
}
