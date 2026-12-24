import SwiftUI
import TerminalCore

/// First visit: is it the right server? Later: a warning that cannot be overlooked.
struct HostKeySheet: View {
    let question: HostKeyQuestion
    let session: Session
    @State private var asksAgain = false
    @Environment(\.dismiss) private var dismiss

    private var address: String { question.port == Server.standardPort ? question.host : "\(question.host):\(question.port)" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(question.isChanged ? T("This is not the same server as before") : T("First visit"))
                    .font(.landscape)
                    .foregroundStyle(question.isChanged ? Color.warning : Color.moon)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("hostkey.title")

                if case .changed(let old) = question.kind {
                    Text(T("%@ has another key than last time. Either it was installed anew, or somebody stands between you and it and wants your password. Nothing has been sent yet.", address))
                        .foregroundStyle(Color.moon)
                    fingerprint(T("Until now"), old)
                    fingerprint(T("Now"), question.key)
                } else {
                    Text(T("%@ shows this fingerprint. If you can, compare it with the one of the server. From now on the app remembers it and warns you when it changes.", address))
                        .foregroundStyle(Color.moon)
                    fingerprint(T("Fingerprint"), question.key)
                    Text(T("On the server it is shown by"))
                        .font(.footnote).foregroundStyle(Color.mist)
                    Text(verbatim: "ssh-keygen -lf /etc/ssh/ssh_host_\(question.key.kind.lowercased())_key.pub")
                        .font(.machine()).foregroundStyle(Color.mist).textSelection(.enabled)
                        .padding(.top, -12)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                if question.isChanged {
                    Button(T("Do not connect")) { answer(false) }
                        .buttonStyle(GlowButtonStyle())
                        .accessibilityIdentifier("hostkey.stop")
                    Button(T("I know why it changed")) { asksAgain = true }
                        .buttonStyle(PlainButtonStyle(tint: .warning))
                        .accessibilityIdentifier("hostkey.changed")
                } else {
                    Button(T("Trust and log in")) { answer(true) }
                        .buttonStyle(GlowButtonStyle())
                        .accessibilityIdentifier("hostkey.trust")
                    Button(T("Cancel")) { answer(false) }
                        .buttonStyle(PlainButtonStyle())
                        .accessibilityIdentifier("hostkey.cancel")
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .background(Color.sky)
        }
        .background(Color.sky)
        .presentationDetents([.large])
        .presentationBackground(Color.sky)
        .confirmationDialog(T("Trust the new key?"), isPresented: $asksAgain, titleVisibility: .visible) {
            Button(T("Trust the new key and log in"), role: .destructive) { answer(true) }
            Button(T("Do not connect"), role: .cancel) { answer(false) }
        } message: {
            Text(T("Only if you or somebody you know has installed the server anew."))
        }
    }

    private func answer(_ trust: Bool) {
        session.answer(trust: trust)
        dismiss()
    }

    private func fingerprint(_ title: String, _ key: HostKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(Color.mist)
            // In two rows of equal length, so that two fingerprints can be compared letter by letter.
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: key.kind)
                Text(verbatim: String(key.fingerprint.prefix(25)))
                Text(verbatim: String(key.fingerprint.dropFirst(25)))
            }
            .font(.machine(.callout)).foregroundStyle(Color.moon)
            .lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.lift, in: RoundedRectangle(cornerRadius: 10))
        .contextMenu { Button(T("Copy")) { UIPasteboard.general.string = key.fingerprint } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(key.kind), \(key.fingerprint)")
    }
}
