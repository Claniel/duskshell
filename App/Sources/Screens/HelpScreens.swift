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
            Tip(what: T("Two fingers"), how: T("Apart or together: bigger or smaller letters. Both to the side: the next terminal.")),
            Tip(what: T("The small bars at the top"), how: T("One for each open terminal. A tap opens the menu, a swipe leads to the next one.")),
            Tip(what: T("Swipe from the left edge"), how: T("Back to all servers. The terminal stays open.")),
        ]
    }

    private var keys: [Tip] {
        [
            Tip(what: "ctrl, alt", how: T("Tap once: for the next key. Twice: stays on. A third time: off. ctrl works with Cyrillic letters too.")),
            Tip(what: "^C", how: T("Ctrl and C together. Stops what is running.")),
        ]
    }

    /// All finished combinations, with what they usually do.
    private let combinations = KeyID.allCases.filter { if case .control = $0.kind { $0 != .controlC } else { false } }

    var body: some View {
        List {
            Section(T("Fingers on the text")) { ForEach(fingers, content: row) }.listRowBackground(Color.card)
            Section(T("Keys")) {
                ForEach(keys, content: row)
                icon("text.cursor", T("While you type a command, up to three suggestions stand above the keys. A tap writes the rest of the line, Return is up to you. They come from sessions that are running, your saved commands and the history of the server. Settings can switch them off."))
                icon("square.grid.2x2", T("All keys, your commands, the history of the server, and themes."))
                icon("key.horizontal", T("Types the saved password when sudo asks for it. Before that the phone looks at your face or asks for its code."))
                icon("keyboard.chevron.compact.down", T("Hides everything, so that the whole screen is for reading."))
                icon("keyboard", T("Brings the keyboard back."))
            }
            .listRowBackground(Color.card)
            Section(T("Finished combinations")) {
                ForEach(combinations, id: \.self) { key in
                    HStack(spacing: 14) {
                        Text(verbatim: key.label).font(.machine(.body)).frame(width: 38, alignment: .leading)
                        Text(key.word).font(.subheadline).foregroundStyle(Color.mist)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .listRowBackground(Color.card)
            Section(T("Several people in one screen")) {
                Text(T("GNU screen keeps the size of the big window when you join with screen -x. The app fits the session to your phone when you come in and when the keyboard opens or closes. The others then see it in that size too. When you leave with ctrl and a, then d, they get their size back."))
                Text(T("By hand: tap the small bars at the top and choose “Fit to this screen”."))
            }
            .listRowBackground(Color.card)
            Section(T("Protection")) {
                Text(T("Every connection to a server is encrypted. Tap the small bars at the top and choose “Encrypted connection” to see how, and to use a key instead of the password."))
            }
            .listRowBackground(Color.card)
            Section(T("When you leave the app")) {
                Text(T("iOS ends the connection about half a minute later. When you come back, the app connects again by itself. With “Keep my work running” in the form of the server you are then exactly where you were."))
                Text(T("On the server this needs tmux:"))
                Text(verbatim: "apt install tmux\ndnf install tmux").font(.machine()).textSelection(.enabled)
            }
            .listRowBackground(Color.card)
        }
        .foregroundStyle(Color.moon)
        .screenLook(T("Help"))
        .toolbar {
            if isSheet { ToolbarItem(placement: .confirmationAction) { Button(T("Done")) { dismiss() } } }
        }
        .tint(.glow)
        .presentationBackground(Color.night)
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
            T("Names, addresses and fingerprints of your servers and your saved commands are stored on this phone. They are part of your own backup, if you make one."),
            T("The history of a server is read through your own login: when you open it, and for the suggestions when you type. It stays in memory while the terminal is open and is never stored on the phone. If you switch the suggestions off, it is only read when you open it."),
            T("The commands that you type in an open terminal are remembered in the same way. What the server does not show while you type it, such as a password, is not used and not kept."),
            T("The app asks your server which sessions of screen and tmux are running, and which programs have a terminal there, to suggest names and to fit a shared screen. The answers are not stored."),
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

    private let parts: [Part] = [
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
    private let themes: [Part] = [
        Part(name: "Tokyo Night", licence: "Apache 2.0, Folke Lemaitre", file: "theme-tokyonight"),
        Part(name: "Catppuccin", licence: "MIT, Catppuccin", file: "theme-catppuccin"),
        Part(name: "Rosé Pine", licence: "MIT, Rosé Pine", file: "theme-rosepine"),
        Part(name: "Everforest", licence: "MIT, sainnhe", file: "theme-everforest"),
        Part(name: "Kanagawa", licence: "MIT, Tommaso Laurenzi", file: "theme-kanagawa"),
        Part(name: "Flexoki", licence: "MIT, Steph Ango", file: "theme-flexoki"),
        Part(name: "Ayu", licence: "MIT, Ike Kurghinyan", file: "theme-ayu"),
        Part(name: "Night Owl", licence: "MIT, Sarah Drasner", file: "theme-nightowl"),
        Part(name: "Solarized", licence: "MIT, Ethan Schoonover", file: "theme-solarized"),
        Part(name: "Gruvbox", licence: "MIT/X11, Pavel Pertsev", file: "theme-gruvbox"),
        Part(name: "Nord", licence: "MIT, Sven Greb", file: "theme-nord"),
        Part(name: "Dracula", licence: "MIT, Dracula Theme", file: "theme-dracula"),
    ]

    var body: some View {
        List {
            Section { rows(parts) } header: {
                Text(T("This app stands on the work of others. Thank you."))
                    .textCase(nil).font(.subheadline).foregroundStyle(Color.mist)
            }
            .listRowBackground(Color.card)
            Section { rows(themes) } header: {
                Text(T("Themes")).foregroundStyle(Color.mist)
            }
            .listRowBackground(Color.card)
        }
        .screenLook(T("Thanks and licences"))
    }

    private func rows(_ parts: [Part]) -> some View {
        ForEach(parts) { part in
            NavigationLink(value: SettingsPage.licence(name: part.name, file: part.file)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: part.name).font(.headline).foregroundStyle(Color.moon)
                    Text(verbatim: part.licence).font(.footnote).foregroundStyle(Color.mist)
                }
            }
        }
    }
}

struct LicenceText: View {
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
