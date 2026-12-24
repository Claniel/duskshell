import DuskLogic
import SwiftUI

/// Everything on one page.
struct HelpView: View {
    var isSheet: Bool
    @Environment(\.dismiss) private var dismiss

    private struct Tip: Identifiable {
        let id = UUID()
        let what: String
        let how: String
    }

    private var fingers: [Tip] {
        [
            Tip(what: T("Tap twice"), how: T("The Tab key. The server completes the name that you have begun.")),
            Tip(what: T("Hold"), how: T("Marks a word. Pull the ends to mark more, then choose Copy. While something is marked, the picture stands still.")),
            Tip(what: T("Swipe"), how: T("Scrolls back to older text, also in tmux, htop and less. The small arrow leads back to the end.")),
            Tip(what: T("Two fingers"), how: T("Make the letters bigger or smaller.")),
            Tip(what: T("Swipe on the name at the top"), how: T("Changes to the next open server.")),
        ]
    }

    private var keys: [Tip] {
        [
            Tip(what: "ctrl, alt", how: T("Tap once: for the next key. Twice: stays on. A third time: off. ctrl works with Cyrillic letters too.")),
            Tip(what: "^C", how: T("Ctrl and C together. Stops what is running.")),
        ]
    }

    var body: some View {
        List {
            Section(T("Fingers on the text")) { ForEach(fingers, content: row) }.listRowBackground(Color.lift)
            Section(T("Keys")) {
                ForEach(keys, content: row)
                icon("square.grid.3x2", T("Mini keyboard with finished combinations, F keys and signs."))
                icon("keyboard.chevron.compact.down", T("Hides everything, so that the whole screen is for reading."))
                icon("keyboard", T("Brings the keyboard back."))
            }
            .listRowBackground(Color.lift)
            Section(T("When you leave the app")) {
                Text(T("iOS ends the connection about half a minute later. When you come back, the app connects again by itself. With “Keep my work running” in the form of the server you are then exactly where you were."))
                Text(T("On the server this needs tmux:"))
                Text(verbatim: "apt install tmux\ndnf install tmux").font(.machine()).textSelection(.enabled)
            }
            .listRowBackground(Color.lift)
        }
        .foregroundStyle(Color.moon)
        .screenLook(T("Help"))
        .toolbar {
            if isSheet { ToolbarItem(placement: .confirmationAction) { Button(T("Done")) { dismiss() } } }
        }
        .tint(.glow)
        .presentationBackground(Color.sky)
    }

    private func row(_ tip: Tip) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(tip.what).font(.headline)
            Text(tip.how).font(.subheadline).foregroundStyle(Color.mist)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func icon(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).font(.subheadline).foregroundStyle(Color.mist) } icon: { Image(systemName: symbol).foregroundStyle(Color.glow) }
    }
}

struct PrivacyScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(PrivacyScreen.paragraphs, id: \.self) { Text($0) }
            }
            .foregroundStyle(Color.moon)
            .padding(20)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .screenLook(T("Privacy"))
    }

    static var paragraphs: [String] {
        [
            T("This app collects nothing. There is no account, no advertising, no statistics and no server of ours."),
            T("What you type goes to one place only: the server that you have entered yourself, encrypted with SSH."),
            T("Names, addresses and fingerprints of your servers are stored on this phone. They are part of your own backup, if you make one."),
            T("Passwords and secret keys lie in the Keychain, only on this phone and only while it is unlocked. They are in no backup."),
            T("The clipboard is only read when you choose Paste."),
            T("If you delete the app, everything of it on this phone is gone."),
        ]
    }
}

/// Whose work is inside.
struct ThanksScreen: View {
    private struct Part: Identifiable {
        let name: String
        let licence: String
        let file: String
        var id: String { name }
    }

    private let parts = [
        Part(name: "SwiftTerm", licence: "MIT, Miguel de Icaza", file: "SwiftTerm"),
        Part(name: "SwiftNIO SSH", licence: "Apache 2.0, Apple", file: "swift-nio-ssh"),
        Part(name: "SwiftNIO", licence: "Apache 2.0, Apple", file: "swift-nio"),
        Part(name: "Swift Crypto", licence: "Apache 2.0, Apple", file: "swift-crypto"),
        Part(name: "Swift ASN.1", licence: "Apache 2.0, Apple", file: "swift-asn1"),
        Part(name: "Swift Atomics", licence: "Apache 2.0, Apple", file: "swift-atomics"),
        Part(name: "Swift Collections", licence: "Apache 2.0, Apple", file: "swift-collections"),
        Part(name: "Swift System", licence: "Apache 2.0, Apple", file: "swift-system"),
        Part(name: "JetBrains Mono", licence: "SIL Open Font License 1.1", file: "JetBrainsMono"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(parts) { part in
                    NavigationLink { LicenceText(name: part.name, file: part.file) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: part.name).font(.headline).foregroundStyle(Color.moon)
                            Text(verbatim: part.licence).font(.footnote).foregroundStyle(Color.mist)
                        }
                    }
                }
            } header: {
                Text(T("This app stands on the work of others. Thank you."))
                    .textCase(nil).font(.subheadline).foregroundStyle(Color.mist)
            }
            .listRowBackground(Color.lift)
        }
        .screenLook(T("Thanks and licences"))
    }
}

private struct LicenceText: View {
    let name: String
    let file: String

    private var text: String {
        Bundle.main.url(forResource: file, withExtension: "txt", subdirectory: "Licences").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    var body: some View {
        ScrollView {
            Text(verbatim: text).font(.footnote).foregroundStyle(Color.moon).textSelection(.enabled)
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenLook(name)
    }
}
