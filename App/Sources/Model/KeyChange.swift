import Foundation
import Observation
import TerminalCore

/// A key instead of the password, in one step: make it, put its public half on the server through the open connection, log
/// in with it once, and only then change the saved server. If anything goes wrong, everything stays as it was.
@MainActor @Observable
final class KeyChange {
    enum Step: Equatable {
        case ready
        case adding, trying
        case done
        case failed(String)
    }

    private(set) var step = Step.ready
    @ObservationIgnored private let session: Session

    init(_ session: Session) { self.session = session }

    /// For a server that is saved with a password and is connected right now.
    var isPossible: Bool { session.saved?.login == .password && session.openConnection is SSHConnection }
    var isBusy: Bool { step == .adding || step == .trying }

    func start() async {
        guard !isBusy, isPossible, var saved = session.saved, let connection = session.openConnection as? SSHConnection else { return }
        let store = ServerStore.shared
        step = .adding
        // One from an earlier try stands on the server already, so it is taken again.
        var made = store.keys.last { $0.madeFor == saved.id }
        var key = made.flatMap { Keychain.read(.privateKey, for: $0.id) }.flatMap(SavedKey.read)
        let isNew = key == nil
        if key == nil {
            var new = SavedKey.make(name: saved.title)
            new.key.madeFor = saved.id
            do { try store.add(new.key, secret: new.secret) } catch {
                step = .failed(T("The Keychain of the phone did not accept the key. Unlock the phone and try again."))
                return
            }
            (made, key) = (new.key, SavedKey.read(new.secret))
        }
        guard let made, let key else { return step = .failed(T("The key could not be made.")) }

        switch await connection.authorize(key) {
        case .ready: break
        case .failed:
            if isNew { store.delete(made) }
            return step = .failed(T("The server did not let the app write to ~/.ssh/authorized_keys. You still log in with the password."))
        case .noAnswer:
            if isNew { store.delete(made) }
            return step = .failed(T("The server did not answer. You still log in with the password."))
        }

        step = .trying
        if let problem = await SSHConnection.problem(with: key, at: saved.server, knownHosts: store.knownHosts) {
            let why = problem == .keyNotAccepted ? T("The key is on the server, but the server does not accept it. It may not allow logging in with keys.") : problem.words.title + "."
            return step = .failed(why + " " + T("You still log in with the password."))
        }
        // Somebody may have changed the server in its form meanwhile.
        guard let now = store.server(saved.id), now == saved else { return step = .failed(T("The saved server has changed meanwhile. Nothing was changed.")) }
        saved.login = .key(made.id)
        saved.keepsPassword = true
        do {
            try store.save(saved, password: nil)
            step = .done
        } catch {
            step = .failed(T("The Keychain of the phone did not accept the change. You still log in with the password."))
        }
    }
}
