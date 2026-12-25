import DuskLogic
import Foundation
import Network
import Observation
import SwiftUI
import TerminalCore
import UIKit

/// All servers that are open, which one is looked at, and what lies above the screen.
@MainActor @Observable
final class SessionManager {
    static let shared = SessionManager()

    /// The three places of the bar at the bottom.
    enum Place: CaseIterable { case servers, open, settings }

    /// Something that comes up from below and goes away again. There is one at a time.
    enum Sheet: Identifiable {
        /// nil: a new server.
        case form(SavedServer?)
        case why(Session)
        case question(Session, HostKeyQuestion)
        case proof(Session.Proof)
        case help, keyRow
        /// nil: a new command.
        case command(SavedCommand?)

        var id: String {
            switch self {
            case .form(let server): "form \(server?.id.uuidString ?? "")"
            case .why(let session): "why \(session.id)"
            case .question(let session, _): "question \(session.id)"
            case .proof(let proof): "proof \(proof.id)"
            case .help: "help"
            case .keyRow: "keyRow"
            case .command(let command): "command \(command?.id.uuidString ?? "")"
            }
        }
    }

    private(set) var sessions: [Session] = []
    /// nil: the lists.
    var current: Session? { didSet { current?.lastSeen = .now } }
    var place = Place.servers { didSet { if place != oldValue { awaited = nil } } }
    /// The sheet that the person wants. The questions of a server come by themselves, see `sheet`.
    var wanted: Sheet? { didSet { if oldValue != nil, wanted == nil { holdQuestions(atLeast: .milliseconds(600)) } } }

    /// The one that was tapped last. As soon as it is connected it shows itself.
    @ObservationIgnored private var awaited: Session?
    /// Saved in the form with "Save and connect". Connects when the form is gone.
    @ObservationIgnored private var afterForm: SavedServer?
    /// How big a terminal was last time, so that a new one starts with the right number of rows.
    @ObservationIgnored var area = CGSize.zero
    @ObservationIgnored private var goodbye = UIBackgroundTaskIdentifier.invalid
    private var holdsQuestions = false
    @ObservationIgnored private var release: Task<Void, Never>?
    @ObservationIgnored private let network = NWPathMonitor()
    @ObservationIgnored private var hadNetwork = true

    init() {
        AppSettings.shared.onChange = { [weak self] in
            self?.sessions.forEach { $0.terminal.apply(.shared) }
        }
        // As soon as there is a network again, nobody has to wait for the next attempt.
        network.pathUpdateHandler = { [weak self] path in
            let hasNetwork = path.status == .satisfied
            Task { @MainActor in self?.networkChanged(hasNetwork) }
        }
        network.start(queue: .global(qos: .utility))
    }

    // MARK: What there is

    /// The terminals: everything that has been connected once. What never was only stands on its card in the list.
    var open: [Session] { sessions.filter(\.wasOpen) }

    func sessions(of server: SavedServer) -> [Session] { sessions.filter { $0.serverID == server.id } }

    // MARK: Opening

    /// One tap on a card: back to the terminal of this server, or a new one.
    func open(_ server: SavedServer) { open(serverID: server.id) }
    func openPractice() { open(serverID: nil) }

    private func open(serverID: UUID?) {
        let own = sessions.filter { $0.serverID == serverID }
        if let session = own.filter(\.wasOpen).max(by: { $0.lastSeen < $1.lastSeen }) {
            if !session.isLive { session.connectAgain() }
            show(session)
        } else if let session = own.first {
            awaited = session
            if !session.isLive { session.connectAgain() }
        } else {
            let session = add(serverID: serverID)
            awaited = session
            session.begin()
        }
    }

    func tryAgain(_ session: Session) {
        awaited = session
        session.connectAgain()
    }

    /// One more terminal on the same server, from the menu of the first one.
    func openAnother(like session: Session) {
        let another = add(serverID: session.serverID)
        show(another)
    }

    private func add(serverID: UUID?) -> Session {
        let taken = Set(sessions.filter { $0.serverID == serverID }.map(\.number))
        let session = Session(serverID: serverID, number: (1...).first { !taken.contains($0) } ?? 1)
        sessions.append(session)
        // It connects before anybody sees it. The server should hear at once how many rows there are.
        session.terminal.frame = CGRect(origin: .zero, size: area == .zero ? Self.guessedArea : area)
        session.terminal.layoutIfNeeded()
        return session
    }

    private static var guessedArea: CGSize {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first else { return CGSize(width: 365, height: 380) }
        let size = window.bounds.size, inset = window.safeAreaInsets
        let keyboard = AppSettings.shared.keyboardRoom.height(width: size.width, window: size.height, bottom: inset.bottom)
        return CGSize(
            width: size.width - inset.left - inset.right - 10,
            height: max(size.height - inset.top - PillBar.height + PillBar.rise - keyboard - KeyRowView.height - 3, 80))
    }

    func show(_ session: Session) {
        awaited = nil
        withAnimation(Animation.quiet) { current = session }
    }

    func showLists() { withAnimation(Animation.quiet) { current = nil } }

    /// A session is connected, for the first time or again.
    func opened(_ session: Session) {
        guard awaited === session, current == nil, wanted == nil else { return }
        // Its first letters come together with it.
        show(session)
    }

    func close(_ session: Session) {
        session.close()
        let index = open.firstIndex { $0.id == session.id } ?? 0
        sessions.removeAll { $0.id == session.id }
        if awaited === session { awaited = nil }
        guard current?.id == session.id else { return }
        let left = open
        withAnimation(Animation.quiet) { current = left.isEmpty ? nil : left[min(index, left.count - 1)] }
    }

    /// Swiping on the small bars, or with two fingers.
    func step(_ direction: Int) {
        let open = self.open
        guard open.count > 1, let current, let index = open.firstIndex(where: { $0.id == current.id }) else { return }
        self.current = open[(index + direction + open.count) % open.count]
    }

    // MARK: Sheets

    var sheet: Sheet? {
        if let wanted { return wanted }
        guard !holdsQuestions else { return nil }
        for session in sessions {
            if case .asking(let question) = session.phase { return .question(session, question) }
            if let proof = session.proof { return .proof(proof) }
        }
        return nil
    }

    /// A sheet that comes in the moment in which another one has just gone is lost now and then: iOS refuses it, and
    /// SwiftUI believes that it is there. A server in the same Wi-Fi answers that fast. So its questions wait until the
    /// screen is really free.
    private func holdQuestions(atLeast time: Duration) {
        holdsQuestions = true
        release?.cancel()
        release = Task {
            try? await Task.sleep(for: time)
            for _ in 0..<20 where !Task.isCancelled && Self.isSomethingPresented { try? await Task.sleep(for: .milliseconds(60)) }
            if !Task.isCancelled { holdsQuestions = false }
        }
    }

    private static var isSomethingPresented: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }

    /// Pushed down by a finger, or answered.
    func sheetIsClosed() {
        if wanted != nil {
            wanted = nil
        } else if case .proof(let proof) = sheet {
            proof.answer(nil)
        }
    }

    /// Only when the form has left, otherwise the question about the fingerprint would come while it is still going.
    func connectAfterForm(_ server: SavedServer) { afterForm = server }

    func sheetIsGone() {
        holdQuestions(atLeast: .milliseconds(250))
        if let server = afterForm {
            afterForm = nil
            sessions(of: server).forEach(close)
            open(server)
        } else if sheet == nil {
            _ = current?.terminal.becomeFirstResponder()
        }
    }

    #if DEBUG
        /// For the tests: what the app believes, and what is really on the screen.
        var trace: String {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let above = scenes.flatMap(\.windows).compactMap { window -> String? in
                guard let shown = window.rootViewController?.presentedViewController else { return nil }
                return "\(type(of: shown)) going \(shown.isBeingDismissed) coming \(shown.isBeingPresented)".replacingOccurrences(of: "_", with: "")
            }
            return "sheet \(sheet?.id.prefix(9) ?? "none"), holds \(holdsQuestions), wanted \(wanted?.id.prefix(6) ?? "none"), above \(above), state \(scenes.map(\.activationState.rawValue)), sessions "
                + sessions.map { "\(String(describing: $0.phase).prefix(12)) \($0.seen.joined(separator: " "))" }.joined(separator: "; ")
        }
    #endif

    // MARK: Background

    /// iOS lets an app go on for about half a minute.
    func enteredBackground() {
        guard goodbye == .invalid, sessions.contains(where: { !$0.isPractice && $0.isLive }) else { return }
        goodbye = UIApplication.shared.beginBackgroundTask(withName: "keep connections") { [weak self] in
            MainActor.assumeIsolated { self?.fallAsleep() }
        }
    }

    private func fallAsleep() {
        Task {
            for session in sessions { await session.fallAsleep() }
            // `close()` only hands the goodbye over. It needs a moment to get out of the phone.
            try? await Task.sleep(for: .milliseconds(400))
            endGoodbye()
        }
    }

    func cameBack() {
        endGoodbye()
        // A failure from before is no news any more. The next tap tries again.
        for session in sessions where !session.wasOpen && !session.isLive && !isShown(session) { close(session) }
        for session in sessions { session.wakeUp() }
    }

    private func isShown(_ session: Session) -> Bool {
        if case .why(let shown) = wanted { return shown.id == session.id }
        return current?.id == session.id
    }

    private func networkChanged(_ hasNetwork: Bool) {
        defer { hadNetwork = hasNetwork }
        guard hasNetwork, !hadNetwork, UIApplication.shared.applicationState == .active else { return }
        for session in sessions { session.wakeUp() }
    }

    private func endGoodbye() {
        guard goodbye != .invalid else { return }
        UIApplication.shared.endBackgroundTask(goodbye)
        goodbye = .invalid
    }
}
