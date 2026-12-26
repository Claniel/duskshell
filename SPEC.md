# Duskshell: a terminal for the iPhone

A clean, dark SSH terminal. You save a server once (name, address, port, password), tap it, and work. No ads, no account, no tracking, nothing is sent anywhere except to your own server.

## What decides whether it is finished
1. **Log in with name, password, IP and port.** Saved servers in a list, one tap to connect. Pasting `ssh root@203.0.113.5 -p 2222` into the address field fills all fields.
2. **A mini keyboard with the keys that the iPhone lacks,** for all combinations of Linux.
3. **A button that hides the keyboard,** so that the whole terminal can be read.
4. **A double tap with the finger on the terminal is the Tab key.**
5. **Copy by holding and marking,** with handles to change the marked part.
6. **Dark, modern, beautiful, easy.**
7. **Everything the App Store asks for.** No ads and nothing of the kind.

## How it behaves
**Keys**
- A row above the keyboard, always the same height: `esc` `tab` `ctrl` `alt` arrows `|` `/` `-` `~` and more by swiping. Arrows and delete repeat while held.
- `ctrl` and `alt`: one tap for the next key, second tap keeps them on, third tap switches them off. One sees clearly which of the three it is.
- `ctrl` works with a Cyrillic keyboard too: the letter that sounds or stands like the Latin one (the Cyrillic `с` gives Ctrl+C, wherever it stands).
- A panel in the place of the iPhone keyboard, in the same height, so that the text does not jump. Four tabs:
  - **Keys:** all of them in groups of four: combinations, arrows, Home, End, PgUp, PgDn, Ins, Del, F1 to F12, signs. Above them "Arrange" (the row) and "Password" (types the saved password of this server, for `sudo`: only after Face ID or the code of the phone, never shown, without Return, and with one more question where nobody asks for a password).
  - **Commands:** saved ones. A tap types a command without Return, holding it gives run, edit, delete.
  - **History:** what was typed on the server before, newest first, each once, with a search field. Read from the file of the shell (bash, zsh, fish) through a second channel of the same login when the tab is opened. Only shown, never stored.
  - **Themes:** small pictures of each, a tap changes the terminal at once. Smaller and bigger letters.
- **Suggestions:** at most three, directly above the key row, only while somebody types a command behind the prompt of a shell. First the sessions of `screen` and `tmux` that are running, where such a name belongs, then the saved commands, the history of the server, and common commands. A tap writes the rest, without Return. Nothing that the server does not show, and nothing while a program has the whole screen. They never cover the line that is typed, and the server never hears of another size because of them. Can be switched off.
- The row can be rearranged in the settings. Bluetooth keyboards work with all combinations.
- The iPhone must not "help": no autocorrect, no capital letter, no smart quotes, no suggestions. Dictation and emoji may work.

**Reading**
- The button with the keyboard hides everything except a thin line with the button that brings it back. The terminal really gets more rows (the server is told the new size).
- One finger scrolls the history. In programs that want the mouse (tmux, htop, less) it scrolls there. Two fingers change the size of the letters.
- New output does not pull somebody down who has scrolled up. A small arrow leads back to the end.

**Touch**
- Double tap: Tab. A short light vibration. Can be switched off or changed in the settings.
- Hold: a word is marked, handles at both ends, drag beyond the edge scrolls, menu Copy, Paste, Select all. Lines that only wrapped are copied as one line. Paste asks first when the text has several lines and the program has no bracketed paste.
- Links can be opened from the menu, never by a plain tap.

**Connection**
- First visit: the fingerprint of the server is shown, once. If it ever changes, a clear warning stops the login. Never skip this quietly.
- iOS ends connections about half a minute after the app goes to the background. The app says so honestly, keeps the picture, and reconnects by itself on return.
- Per server a switch **"Keep my work running"**: uses `tmux` on the server (`new-session -A`), so that after a break one is exactly where one was. If the server has no tmux, it says how to install it and works without.
- **A shared `screen`** takes the size of the phone after somebody has joined it, and after every change of the size that has settled. Asked and told in a second channel, never typed. Those who are still in it get their size back afterwards. Can be switched off, and done by hand from the menu.
- Several terminals open at once, also several on one server. Change by swiping on the small bars at the top, with two fingers to the side, or from the list "Open".
- One tap on a card connects. One stays in the list until the terminal is ready. If it fails, the card says so, and a tap on it says why.
- Errors in plain words with what to do: wrong password, nobody answers at this address, refused (wrong port?), too old encryption, no internet.

**Safety**
- Passwords and keys only in the Keychain, only on this device, only while it is unlocked. Never in a log, a backup, a crash report or the clipboard.
- Optional lock with Face ID. The picture in the app switcher is covered.
- The menu of a terminal shows how its connection is protected: only what both sides have really agreed on, and the fingerprint.
- A key instead of the password in one step, for a server that is connected: make it, add its public line on the server, log in with it once, and only then change the saved server. The password stays valid on the server, and in the Keychain for `sudo`.
- Login with a key: make an Ed25519 key in the app and copy its public part, or paste an existing OpenSSH key. After the password works, not before.

**Practice server**
- A built-in one without a network ("Try it without a server"): a few commands, colours, something that runs until Ctrl+C, a file name long enough to complete with Tab. It says clearly that it is practice. Reviewers of Apple need it, new people too.

**Language:** English, whatever the phone speaks. What is typed and shown in the terminal can be in any language, Cyrillic too.

## Look
Dark first. The terminal can wear other themes, light ones too, the rest of the app stays dark. Its own look, not a copy of another terminal and not black with one neon colour: the hour after sunset. Decide palette, type and one memorable detail, write them into DESIGN.md with reasons before building. The terminal font: JetBrains Mono (OFL) with Cyrillic, bundled. At least contrast 4.5 to 1 for every text. Works on the smallest iPhone (SE) and the biggest, upright and lying, and acceptably on an iPad. Dynamic Type and VoiceOver outside of the terminal. "Reduce motion" respected.

## How it is built
- Swift, SwiftUI, iOS 17 and newer. `Core/` is a Swift package without UIKit, so that it can be tested on Linux. `App/` is the app. Project file made by XcodeGen from `project.yml`.
- SSH: apple/swift-nio-ssh (Apache-2.0). Terminal: migueldeicaza/SwiftTerm (MIT). Fixed versions. Nothing else without a good reason, everything listed on a "Thanks" page in the app with its licence.
- Between the two parts:

```swift
public struct TerminalSize: Sendable, Equatable { public var columns: Int; public var rows: Int }
public enum ConnectionEvent: Sendable {
    case connecting
    case hostKey(HostKeyQuestion)          // new or changed, waits for answer(_:)
    case ready
    case output([UInt8])
    case closed(CloseReason)               // plain cases: wrongPassword, refused, noAnswer, hostKeyChanged, ended(status), lost, unsupported...
}
public protocol TerminalConnection: Sendable {
    var events: AsyncStream<ConnectionEvent> { get }
    func start(size: TerminalSize) async
    func send(_ bytes: [UInt8]) async
    func resize(_ size: TerminalSize) async
    func answer(_ question: HostKeyQuestion, trust: Bool) async
    func history() async -> HistoryAnswer
    func typedBefore() async -> [String]?                             // for the suggestions
    func sessions(of program: SessionProgram) async -> [RunningSession]?
    func surroundings() async -> Surroundings                         // screen, tmux, or nothing shared
    func fit(_ screen: SharedScreen) async -> FitAnswer
    func giveSizeBack(_ screen: SharedScreen) async
    func facts() async -> ConnectionFacts?                            // what protects it
    func close() async
}
// SSHConnection(server:credentials:knownHosts:keepAlive:) and PracticeConnection() implement it.
```

## Proof
- `Core/`: tests on Linux in Docker against a real OpenSSH server: right and wrong password, key, size change (`stty size`), 10 MB of output, Cyrillic, a changed host key, a server that disappears in the middle, tmux on and off.
- `App/`: on the iOS simulator in GitHub Actions, with a real `sshd` on the runner: log in with name, password, IP and port; double tap completes a file name; Ctrl+C ends `sleep 100`; hiding the keyboard gives more rows; hold, mark, copy, and the text is on the clipboard; leave the app and come back. Pictures of every screen on the smallest and the biggest iPhone.

## App Store
Everything Apple asks for: a privacy manifest, "Data Not Collected", honest texts for the local network and Face ID, a practice server for the reviewers, accessibility.
