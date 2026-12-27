import DuskLogic
import Foundation
import Observation
import SwiftTerm
import TerminalCore
import UIKit

/// One server that is open: its terminal, its connection, and what happens when the connection breaks.
@MainActor @Observable
final class Session: Identifiable {
    enum Phase: Equatable {
        case connecting
        /// Connecting again after a break. The number of the attempt.
        case reconnecting(Int)
        case asking(HostKeyQuestion)
        case open
        /// iOS has put the app to sleep, so the connection was closed properly before.
        case asleep
        case over(CloseReason)
        /// The password or key is not on this phone, for example after moving to a new one.
        case noSecret
    }

    let id = UUID()
    /// nil: the practice server.
    let serverID: UUID?
    /// There can be several terminals on one server. This is the first, the second, and so on.
    let number: Int
    private(set) var phase: Phase = .connecting { didSet { if phase == .open, oldValue != .open { SessionManager.shared.opened(self) } } }
    /// There is a terminal with something in it. Without it only the list knows this session.
    private(set) var wasOpen = false
    /// When somebody has looked at it, so that a tap on its server leads back to the last one.
    @ObservationIgnored var lastSeen = Date.now
    /// The person has looked at older text. A small arrow leads back.
    var isScrolledUp = false
    private(set) var letters = TerminalSize(columns: 80, rows: 24)

    @ObservationIgnored let terminal: DuskTerminalView
    @ObservationIgnored let suggester = Suggester()
    let fitter = ScreenFitter()
    /// Text that would be carried out line by line. Somebody has to say yes first.
    var pasteToConfirm: String?

    @ObservationIgnored private var connection: (any TerminalConnection)?
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var writer: AsyncStream<Outgoing>.Continuation?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var resizeLater: Task<Void, Never>?
    @ObservationIgnored private var attempts = 0
    @ObservationIgnored private var policy = ReconnectPolicy()
    @ObservationIgnored private var sentSize: TerminalSize?
    @ObservationIgnored private var whenUnmarked: [CheckedContinuation<Void, Never>] = []

    private enum Outgoing: Sendable {
        case bytes([UInt8])
        case size(TerminalSize)
    }

    init(serverID: UUID?, number: Int = 1) {
        self.serverID = serverID
        self.number = number
        terminal = DuskTerminalView(settings: .shared)
        terminal.session = self
        terminal.terminalDelegate = self
        suggester.session = self
        fitter.session = self
    }

    var isPractice: Bool { serverID == nil }
    var saved: SavedServer? { serverID.flatMap(ServerStore.shared.server) }
    var title: String {
        let name = isPractice ? T("Practice") : saved?.title ?? T("Deleted server")
        return number == 1 ? name : "\(name) \(number)"
    }

    var isLive: Bool {
        switch phase {
        case .over, .asleep, .noSecret: false
        default: true
        }
    }

    var isConnecting: Bool {
        switch phase {
        case .connecting, .reconnecting, .asking: true
        default: false
        }
    }

    /// It did not work, and somebody has to know why.
    var hasFailed: Bool {
        switch phase {
        case .noSecret: true
        case .over(.closed), .over(.ended): false
        case .over: true
        default: false
        }
    }

    /// What happened, in words.
    var trouble: (title: String, advice: String)? {
        switch phase {
        case .asleep: (T("iOS ended the connection"), T("That happens about half a minute after the app goes to the background."))
        case .noSecret: (T("The password is not on this phone"), T("Passwords do not move to a new phone. Type it once more."))
        case .over(let reason): reason.words
        default: nil
        }
    }

    /// Something in the form of the server can help.
    var isInTheForm: Bool {
        switch phase {
        case .noSecret: true
        case .over(let reason): reason.isInTheForm && !isPractice
        default: false
        }
    }

    // MARK: Connecting

    /// Called as soon as the terminal knows how big it is.
    func begin() {
        guard connection == nil, case .connecting = phase else { return }
        open()
    }

    func connectAgain() {
        attempts = 0
        policy.refresh()
        retry?.cancel()
        phase = wasOpen ? .reconnecting(1) : .connecting
        open()
    }

    private func open() {
        drop()
        guard let new = makeConnection() else { return }
        connection = new
        let size = letters
        sentSize = size

        let (outgoing, continuation) = AsyncStream.makeStream(of: Outgoing.self)
        writer = continuation
        // One after the other, so that letters can never overtake each other.
        Task.detached {
            for await item in outgoing {
                switch item {
                case .bytes(let bytes): await new.send(bytes)
                case .size(let size): await new.resize(size)
                }
            }
        }
        reader = Task { [weak self] in
            for await event in new.events {
                await self?.waitWhileMarking()
                guard let self, !Task.isCancelled else { return }
                self.take(event)
            }
        }
        Task.detached { await new.start(size: size) }
    }

    private func makeConnection() -> (any TerminalConnection)? {
        if isPractice { return PracticeConnection() }
        guard let saved else {
            phase = .over(.closed)
            return nil
        }
        let credentials: Credentials
        switch saved.login {
        case .password:
            guard let password = Keychain.read(.password, for: saved.id) else {
                phase = .noSecret
                return nil
            }
            credentials = .password(password)
        case .key(let id):
            guard let text = Keychain.read(.privateKey, for: id), let key = SavedKey.read(text) else {
                phase = .noSecret
                return nil
            }
            credentials = .key(key)
        }
        var server = saved.server
        // Two terminals with the same name would show the same, and throw each other out.
        if number > 1 { server.sessionName += "_\(number)" }
        return SSHConnection(server: server, credentials: credentials, knownHosts: ServerStore.shared.knownHosts) {
            [weak self] prompts in await self?.ask(prompts)
        }
    }

    private func take(_ event: ConnectionEvent) {
        switch event {
        case .connecting:
            break
        case .hostKey(let question):
            phase = .asking(question)
        case .ready:
            if wasOpen { terminal.beginAgain(note: noteAfterBreak) }
            wasOpen = true
            attempts = 0
            policy.isReady()
            phase = .open
            suggester.begin()
            fitter.begin()
            if letters != sentSize { sendSize() }
            UIAccessibility.post(notification: .announcement, argument: T("Connected"))
        case .output(let bytes):
            fitter.output(bytes)
            terminal.feed(byteArray: bytes[...])
            terminal.outputArrived()
        case .closed(let reason):
            finished(reason)
        }
    }

    private var noteAfterBreak: String? {
        // With tmux everything is where it was, so there is nothing to explain.
        saved?.server.keepWorkRunning == true ? nil : T("connected again, this is a new session")
    }

    func answer(trust: Bool) {
        guard case .asking(let question) = phase, let connection else { return }
        phase = .connecting
        Task.detached { await connection.answer(question, trust: trust) }
    }

    private func finished(_ reason: CloseReason) {
        drop()
        if case .again(let pause) = policy.decide(after: reason) {
            attempts += 1
            phase = .reconnecting(attempts)
            retry = Task { [weak self] in
                try? await Task.sleep(for: pause)
                guard let self, !Task.isCancelled, case .reconnecting = self.phase else { return }
                self.open()
            }
            return
        }
        attempts = 0
        phase = .over(reason)
        UIAccessibility.post(notification: .announcement, argument: reason.words.title)
    }

    /// Lets go of the connection without waiting for its last words.
    private func drop() {
        proof?.answer(nil)
        reader?.cancel()
        reader = nil
        writer?.finish()
        writer = nil
        let stay = fitter.takeStay()
        if let old = connection { Task.detached { await Self.leave(old, stay) } }
        connection = nil
    }

    /// Those who are in the same `screen` get their size back before the connection ends. That may take a second, no more.
    private nonisolated static func leave(_ connection: any TerminalConnection, _ stay: SharedScreen?) async {
        if let stay {
            // Closing it ends the question too.
            let limit = Task {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { await connection.close() }
            }
            await connection.giveSizeBack(stay)
            limit.cancel()
        }
        await connection.close()
    }

    func close() {
        retry?.cancel()
        drop()
        phase = .over(.closed)
        terminal.unmark()
    }

    // MARK: One more proof

    /// A question of the server that the password does not answer, a code from another device for example.
    struct Proof: Identifiable {
        let id = UUID()
        let prompts: [LoginPrompt]
        let answer: ([String]?) -> Void
    }

    private(set) var proof: Proof?

    private func ask(_ prompts: [LoginPrompt]) async -> [String]? {
        await withCheckedContinuation { continuation in
            proof = Proof(prompts: prompts) { [weak self] answers in
                guard let self, proof != nil else { return }
                proof = nil
                continuation.resume(returning: answers)
            }
        }
    }

    // MARK: Background

    /// iOS is about to stop the app. A clean goodbye is better than a connection that dies by itself.
    func fallAsleep() async {
        guard !isPractice, isLive else { return }
        retry?.cancel()
        proof?.answer(nil)
        let old = connection, stay = fitter.takeStay()
        connection = nil
        reader?.cancel()
        reader = nil
        writer?.finish()
        writer = nil
        phase = .asleep
        if let old { await Self.leave(old, stay) }
    }

    /// The app is in front again, or the internet is back.
    func wakeUp() {
        switch phase {
        case .open:
            // Short trips do not end the connection. Whether it still lives is asked, not believed.
            if let connection = connection as? SSHConnection { Task.detached { await connection.check() } }
        case .asleep, .reconnecting: connectAgain()
        case .over(.lost), .over(.noInternet): if wasOpen { connectAgain() }
        default: break
        }
    }

    // MARK: Sending

    func send(_ bytes: [UInt8]) {
        guard phase == .open, !bytes.isEmpty else { return }
        suggester.sent(bytes)
        fitter.sent(bytes)
        writer?.yield(.bytes(bytes))
    }

    func paste(_ text: String) {
        guard !text.isEmpty else { return }
        if Pasting.mustAsk(text, bracketed: terminal.wantsBracketedPaste) {
            pasteToConfirm = text
        } else {
            pasteNow(text)
        }
    }

    func pasteNow(_ text: String) {
        pasteToConfirm = nil
        send(Pasting.bytes(for: text, bracketed: terminal.wantsBracketedPaste))
    }

    /// A saved command, or one from the history. Without `runs` it only stands there, and Return is up to the person.
    func type(_ text: String, runs: Bool = false) {
        terminal.unmark()
        terminal.backToTheEnd()
        let bracketed = terminal.wantsBracketedPaste
        let isOneLine = Pasting.lines(in: text) == 1
        // Several lines would be carried out one after the other.
        guard isOneLine || runs || bracketed else {
            pasteToConfirm = text
            return
        }
        send(Pasting.bytes(for: text, bracketed: bracketed && !isOneLine) + (runs ? [0x0D] : []))
    }

    /// The saved password, for `sudo`. Without Return, and it is never shown.
    var hasPassword: Bool { saved?.hasPassword == true }

    func typePassword() {
        guard let serverID, hasPassword, let password = Keychain.read(.password, for: serverID) else { return }
        terminal.unmark()
        terminal.backToTheEnd()
        suggester.beSilent()
        send(Array(password.utf8))
    }

    /// What was typed on the server before. It is shown and forgotten, never stored: it can hold passwords.
    func history() async -> HistoryAnswer { await openConnection?.history() ?? .noAnswer }

    // MARK: Next to the terminal

    /// Can be asked something.
    var openConnection: (any TerminalConnection)? { phase == .open ? connection : nil }

    func typedBefore() async -> [String]? { await openConnection?.typedBefore() }
    func sessions(of program: SessionProgram) async -> [RunningSession]? { await openConnection?.sessions(of: program) }
    func facts() async -> ConnectionFacts? { await openConnection?.facts() }

    /// What stands around the cursor, for the suggestions. nil while a program has the whole screen. In `screen` and
    /// `tmux` there may be a shell nevertheless.
    var rowsWhileTyping: RowsAtCursor? {
        guard phase == .open, !hasFullScreenProgram else { return nil }
        return terminal.rowsAtCursor()
    }

    var hasFullScreenProgram: Bool { terminal.terminalInputStateSnapshot()?.isAlternateBuffer == true && !fitter.isShared }

    private func sendSize() {
        sentSize = letters
        writer?.yield(.size(letters))
        fitter.sizeSent()
    }

    // MARK: Marking

    /// While something is marked nothing may move under the finger. The output waits, and the server with it.
    private func waitWhileMarking() async {
        guard terminal.isMarking else { return }
        await withCheckedContinuation { whenUnmarked.append($0) }
    }

    func markingEnded() {
        let waiting = whenUnmarked
        whenUnmarked = []
        for one in waiting { one.resume() }
    }
}

extension Session: TerminalViewDelegate {
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        let size = TerminalSize(columns: newCols, rows: newRows)
        guard size != letters else { return }
        letters = size
        terminal.unmark()
        // The keyboard and two fingers change the size many times in a moment. The server hears the last one.
        resizeLater?.cancel()
        resizeLater = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard let self, !Task.isCancelled, self.phase == .open, self.letters != self.sentSize else { return }
            self.sendSize()
        }
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) { send(Array(data)) }

    func scrolled(source: TerminalView, position: Double) { terminal.noticeScrolling() }

    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    /// A program on the server puts something on the clipboard (OSC 52), as tmux and vim do. Reading it stays forbidden.
    func clipboardCopy(source: TerminalView, content: Data) {
        guard content.count < 1_000_000, let text = String(data: content, encoding: .utf8), !text.isEmpty else { return }
        UIPasteboard.general.string = text
    }

    func bell(source: TerminalView) { Feedback.keyPressed() }
}
