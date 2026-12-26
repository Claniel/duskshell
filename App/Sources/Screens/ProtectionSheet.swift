import SwiftUI
import TerminalCore

/// Says in plain words how the connection is protected. Only what both sides have really agreed on.
struct ProtectionSheet: View {
    let session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var facts: ConnectionFacts?
    @State private var hasLooked = false
    @State private var change: KeyChange
    @State private var asks = false

    init(session: Session) {
        self.session = session
        _change = State(initialValue: KeyChange(session))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let facts {
                        head
                        details(facts)
                        fingerprint(facts.hostKey)
                        login(facts)
                    } else if hasLooked {
                        Text(T("There is no connection right now, so there is nothing to show."))
                            .foregroundStyle(Color.mist)
                    }
                }
                .padding(20)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .screenLook(session.title)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(T("Done")) { dismiss() }.accessibilityIdentifier("protection.done") }
            }
        }
        .tint(.glow)
        .presentationBackground(Color.night)
        .interactiveDismissDisabled(change.isBusy)
        .task {
            facts = await session.facts()
            hasLooked = true
        }
        .confirmationDialog(T("Use a key instead of the password?"), isPresented: $asks, titleVisibility: .visible) {
            Button(T("Make the key")) { Task { await change.start() } }.accessibilityIdentifier("protection.key.yes")
            Button(T("Cancel"), role: .cancel) {}
        } message: {
            Text(T("The app makes a key, adds its public half to ~/.ssh/authorized_keys on this server and logs in with it from now on, while your password goes on working on the server."))
        }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "lock.fill").font(.title3).foregroundStyle(Color.glow)
                Text(T("Encrypted")).font(.landscape).foregroundStyle(Color.moon).minimumScaleFactor(0.6).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("protection.title")
            Text(T("Somebody who listens in between, for example in a public Wi-Fi, can see that you are connected to this server and how much is sent. They cannot see what you type or what the server answers, and they cannot change it unnoticed."))
                .foregroundStyle(Color.moon)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func details(_ facts: ConnectionFacts) -> some View {
        VStack(spacing: 0) {
            row(T("Encryption"), facts.cipherName, facts.cipher, "protection.cipher")
            Divider().overlay(Color.line)
            row(T("Key exchange"), facts.keyExchangeName, facts.keyExchange, "protection.exchange")
            Divider().overlay(Color.line)
            row(T("You log in with"), facts.usesKey ? T("a key") : T("the password"), nil, "protection.login")
        }
        .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func row(_ title: String, _ value: String, _ exact: String?, _ identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).foregroundStyle(Color.mist)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value).foregroundStyle(Color.moon)
                if let exact, exact != value {
                    Text(verbatim: exact).font(.machine(.caption)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func fingerprint(_ key: HostKey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(T("Fingerprint of the server")).font(.footnote).foregroundStyle(Color.mist)
            // In two rows of equal length, as at the first visit.
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: key.kind)
                Text(verbatim: String(key.fingerprint.prefix(25)))
                Text(verbatim: String(key.fingerprint.dropFirst(25)))
            }
            .font(.machine(.callout)).foregroundStyle(Color.moon)
            .lineLimit(1).minimumScaleFactor(0.5)
            Text(T("The app remembers it. If the server ever shows another one, the login stops before anything secret is sent."))
                .font(.footnote).foregroundStyle(Color.mist)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contextMenu { Button(T("Copy")) { UIPasteboard.general.string = key.fingerprint } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Fingerprint of the server, %@, %@", key.kind, key.fingerprint))
        .accessibilityIdentifier("protection.fingerprint")
    }

    @ViewBuilder private func login(_ facts: ConnectionFacts) -> some View {
        switch change.step {
        case .ready:
            if change.isPossible {
                VStack(alignment: .leading, spacing: 10) {
                    Text(T("A key cannot be guessed as a password can. Its secret half never leaves this phone."))
                        .font(.subheadline).foregroundStyle(Color.mist)
                    Button(T("Use a key instead of the password")) { asks = true }
                        .buttonStyle(GlowButtonStyle())
                        .accessibilityIdentifier("protection.key")
                }
            }
        case .adding, .trying:
            HStack(spacing: 12) {
                ProgressView()
                Text(change.step == .adding ? T("Adding the key on the server") : T("Logging in with the key once")).foregroundStyle(Color.mist)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
        case .done:
            note("checkmark.circle.fill", Color.glow, T("Done. The app has logged in with the key once, and uses it from the next time on. The password stays in the Keychain of this phone, for sudo."), "protection.key.done")
        case .failed(let why):
            VStack(alignment: .leading, spacing: 12) {
                note("exclamationmark.circle.fill", Color.warning, why, "protection.key.failed")
                Button(T("Try again")) { Task { await change.start() } }.buttonStyle(PlainButtonStyle())
            }
        }
    }

    private func note(_ symbol: String, _ tint: Color, _ text: String, _ identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).foregroundStyle(Color.moon).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}
