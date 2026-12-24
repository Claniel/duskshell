import SwiftUI
import TerminalCore

extension CloseReason {
    /// What happened, and what one can do about it.
    var words: (title: String, advice: String) {
        switch self {
        case .noInternet:
            (T("The phone has no internet"), T("Switch on Wi-Fi or mobile data."))
        case .unknownAddress:
            (T("There is no server with this name"), T("Check the address for a typing mistake."))
        case .noAnswer:
            (T("Nobody answers at this address"), T("Is the server on and the address right? For a computer at home, the phone has to be in the same Wi-Fi, and iOS has to allow the app to use the local network."))
        case .refused:
            (T("The server is there, but refuses this port"), T("The usual port is 22. Check whether yours has another one, and whether SSH is running."))
        case .notSSH:
            (T("Something else than SSH answers here"), T("Check the port."))
        case .unsupported:
            (T("The server only offers old encryption"), T("Update OpenSSH on the server, every version since 2014 is fine. If it only lacks a newer key of its own, run “%@” there and start SSH again. Some small routers cannot do it.", "sudo ssh-keygen -A"))
        case .hostKeyChanged:
            (T("Stopped: this is not the same server as before"), T("Nothing was sent. Ask whoever takes care of the server before you go on."))
        case .hostKeyNotTrusted:
            (T("Not logged in"), T("You did not accept the fingerprint. Nothing was sent."))
        case .wrongPassword:
            (T("Wrong name or password"), T("Check both. Upper and lower case matter."))
        case .keyNotAccepted:
            (T("The server does not know this key"), T("Its public line has to stand in the file ~/.ssh/authorized_keys on the server."))
        case .passwordNotAllowed:
            (T("This server only lets keys in"), T("Choose a key instead of the password."))
        case .moreStepsNeeded:
            (T("The server wants one more proof"), T("A code from another device, for example. Without it there is no way in."))
        case .ended(let status):
            if let status, status != 0 {
                (T("Logged out"), T("The last command ended with the number %d.", status))
            } else {
                (T("Logged out"), T("The server has closed the session."))
            }
        case .lost:
            (T("The connection broke"), T("What was running on the server may still be running."))
        case .closedByServer(let text):
            (T("The server closed the connection"), text.isEmpty ? T("Too many attempts in a short time can be the reason. Wait a little.") : text)
        case .closed:
            (T("Disconnected"), T("The text stays here until you close it."))
        }
    }

    /// Does it help to change something in the form of the server?
    var isInTheForm: Bool {
        switch self {
        case .unknownAddress, .refused, .notSSH, .wrongPassword, .keyNotAccepted, .passwordNotAllowed, .noAnswer: true
        default: false
        }
    }
}

/// Stands on the ground, directly below the horizon, as long as the connection is not simply open.
struct StateStrip: View {
    let session: Session
    /// How much room the words need, told again whenever they change.
    var onHeight: (CGFloat) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch session.phase {
            case .open:
                EmptyView()
            case .connecting:
                line(T("Connecting to %@", session.title))
            case .asking:
                line(T("Waiting for your answer"))
            case .reconnecting(let attempt):
                line(attempt > 1 ? T("Connecting again, attempt %d", attempt) : T("Connecting again"))
            case .asleep:
                words(T("iOS ended the connection"), T("That happens about half a minute after the app goes to the background."))
                buttons(form: false)
            case .noSecret:
                words(T("The password is not on this phone"), T("Passwords do not move to a new phone. Type it once more."))
                buttons(form: true)
            case .over(let reason):
                words(reason.words.title, reason.words.advice)
                buttons(form: reason.isInTheForm && !session.isPractice)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, session.phase == .open ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("state")
    }

    private func line(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Color.heather)
            .lineLimit(2)
    }

    private func words(_ title: String, _ advice: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(Color.moon)
                .accessibilityIdentifier("state.title")
            Text(advice).font(.subheadline).foregroundStyle(Color.heather)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func buttons(form: Bool) -> some View {
        HStack(spacing: 10) {
            // The bright button is the one that helps.
            if form {
                Button(T("Change")) { SessionManager.shared.editing = session.saved }
                    .buttonStyle(StripButtonStyle(filled: true))
                    .accessibilityIdentifier("state.change")
            }
            Button(T("Connect again")) { session.connectAgain() }
                .buttonStyle(StripButtonStyle(filled: !form && session.phase != .over(.hostKeyChanged)))
                .accessibilityIdentifier("state.again")
            Button(T("Close")) { SessionManager.shared.close(session) }
                .buttonStyle(StripButtonStyle(filled: false))
                .accessibilityIdentifier("state.close")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

struct StripButtonStyle: ButtonStyle {
    var filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(filled ? Color.ground : Color.glow)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .background(filled ? Color.glow : Color.keyCap, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}
