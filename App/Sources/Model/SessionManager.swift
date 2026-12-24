import Foundation
import Network
import Observation
import UIKit

/// All servers that are open, and which one is looked at.
@MainActor @Observable
final class SessionManager {
    static let shared = SessionManager()

    private(set) var sessions: [Session] = []
    /// nil: the list of servers.
    var current: Session?
    /// The server whose form is open.
    var editing: SavedServer?

    @ObservationIgnored private var goodbye = UIBackgroundTaskIdentifier.invalid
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

    func session(for server: SavedServer) -> Session? { sessions.first { $0.serverID == server.id } }

    /// One tap: goes to the open session of this server or opens one.
    func open(_ server: SavedServer) {
        if let session = session(for: server) {
            if !session.isLive { session.connectAgain() }
            current = session
        } else {
            add(Session(serverID: server.id))
        }
    }

    func openPractice() {
        if let session = sessions.first(where: \.isPractice) {
            if !session.isLive { session.connectAgain() }
            current = session
        } else {
            add(Session(serverID: nil))
        }
    }

    private func add(_ session: Session) {
        sessions.append(session)
        current = session
    }

    func close(_ session: Session) {
        session.close()
        let index = sessions.firstIndex { $0.id == session.id } ?? 0
        sessions.removeAll { $0.id == session.id }
        if current?.id == session.id {
            current = sessions.isEmpty ? nil : sessions[min(index, sessions.count - 1)]
        }
    }

    /// Swiping on the title.
    func step(_ direction: Int) {
        guard sessions.count > 1, let current, let index = sessions.firstIndex(where: { $0.id == current.id }) else { return }
        self.current = sessions[(index + direction + sessions.count) % sessions.count]
    }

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
        for session in sessions { session.wakeUp() }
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
