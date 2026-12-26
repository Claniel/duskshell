# Duskshell

A calm, dark SSH terminal for the iPhone and the iPad. You save a server once, tap it, and work. No ads, no account, no tracking.

<p>
  <img src="docs/list.png" width="24%" alt="The list of saved servers">
  <img src="docs/typing.png" width="24%" alt="The terminal with the key row above the keyboard">
  <img src="docs/keys.png" width="24%" alt="The panel with all keys, in the place of the keyboard">
  <img src="docs/themes.png" width="24%" alt="The themes, each one with a small preview">
</p>

## What it does
* **The keys that the iPhone lacks.** A row above the keyboard with esc, tab, ctrl, alt, signs and arrows. Tap `ctrl` once for the next key, twice to keep it on. It works with a Cyrillic keyboard too. Behind one button lies a panel with all the others, F1 to F12 too, in exactly the place of the keyboard, so the text does not jump.
* **The rest of the line with one tap.** While you type a command, up to three suggestions stand above the keys: sessions of `screen` and `tmux` that are running right now, your saved commands, and what was typed on this server before. A tap writes the rest, Return is up to you. What the server does not show while you type it, a password for example, is never used.
* **A shared `screen` fits your phone.** Join with `screen -x` while somebody with a big window is in it, and the session takes the size of your phone by itself, also when the keyboard opens or closes. The others see it in that size until you leave it or close the terminal, then they get their size back. Can be switched off, and done by hand from the menu.
* **Commands and history.** Save commands and type them with one tap. Search what was typed on the server before (bash, zsh, fish). The history is never stored on the phone.
* **The password for `sudo`.** One key types the saved password, after Face ID, without showing it.
* **27 themes,** dark and light: Dusk, Tokyo Night, Catppuccin, Rosé Pine, Everforest, Kanagawa, Flexoki, Ayu, Night Owl, Solarized, Gruvbox, Nord, Dracula and more. Even the small grey words can be read in each of them.
* **Double tap is Tab.** Anywhere on the text.
* **One button hides the keyboard.** The server gets the new size, so you really see more rows.
* **Hold to mark, then copy.** Two handles, scrolling at the edges, wrapped lines are copied as one.
* **Scrolls where you expect it,** in the history and inside of tmux, htop and less. Two fingers change the size of the letters, or push the next terminal in from the side.
* **Comes back by itself.** iOS ends connections shortly after you leave an app. Duskshell connects again when you return, and with "Keep my work running" (tmux on the server) you are exactly where you were.
* **Careful with secrets.** Passwords and keys lie only in the Keychain of this phone. The fingerprint of a server is shown at the first visit, and if it ever changes, the login stops. A lock with Face ID is there if you want it.
* **Encrypted, and it shows how.** Every connection to a server is encrypted (AES-GCM). One screen says in plain words what somebody in between can see, and which methods are really in use.
* **A key instead of the password,** in one step: the app makes an Ed25519 key, adds its public line on the server, logs in with it once, and only then uses it. The other lines in the file stay, and the password goes on working on the server.
* **A practice server inside,** to try everything without a server.

<p>
  <img src="docs/history.png" width="24%" alt="What was typed on the server before, to search in and to tap">
  <img src="docs/marking.png" width="24%" alt="Marked text with two handles and the menu for copying">
  <img src="docs/reading.png" width="24%" alt="The keyboard is hidden, the whole screen is for reading">
  <img src="docs/login.png" width="24%" alt="The form for a server: address, port, user, password">
  <img src="docs/suggestions.png" width="24%" alt="Three suggestions above the keys while a command is typed">
  <img src="docs/protection.png" width="24%" alt="How the connection is encrypted, and the fingerprint of the server">
</p>

## Onto your iPhone
Needs iOS 17 or newer. It is not in the App Store yet. The file `Duskshell-unsigned.ipa` from the [releases](https://github.com/Claniel/duskshell/releases) is the whole app **without a signature**, and an iPhone only starts signed apps. So a small program on your computer signs it with your own Apple account and puts it onto the phone. A free Apple account is enough.

**With [Sideloadly](https://sideloadly.io)** (Windows or Mac)
1. Install Sideloadly. On Windows it also needs iTunes and iCloud, the versions from Apple's website, not from the Microsoft Store.
2. Connect the iPhone with the cable, unlock it, tap "Trust".
3. Pull `Duskshell-unsigned.ipa` into the window of Sideloadly, type your Apple account, press Start.
4. On the iPhone: **Settings, General, VPN & Device Management**, tap your account, then **Trust**.
5. On the iPhone: **Settings, Privacy & Security, Developer Mode**, switch it on. The phone restarts once.

**With [AltStore Classic](https://altstore.io)** (Windows or Mac, renews the app by itself)
1. Install AltServer on the computer and with it AltStore on the iPhone, as [their guide](https://faq.altstore.io) shows. Steps 4 and 5 from above are needed here too.
2. Open this page on the iPhone and download `Duskshell-unsigned.ipa`.
3. In AltStore: **My Apps**, the **+** at the top, choose the file.

With a free account Apple lets an app run for **7 days**, then it has to be signed again. Both programs can do that by themselves while the computer is on and in the same Wi-Fi. Your servers stay. With a paid developer account it is a year. If you do not want to type your main Apple account into such a program, make a second one only for this.

## What it cannot do yet
* Log in with RSA or ECDSA keys. Ed25519 works, and the app can make one for you.
* Talk to very old servers (OpenSSH before 6.2) and to some small routers.
* Copy files, forward ports.
* Agree on keys in a way that is also safe from the quantum computers of the future (`mlkem768x25519-sha256`). The library for SSH does not have it yet.
* Fit a shared `screen` that runs behind another `ssh`, or that belongs to somebody else. There the menu can press the keys of `screen` for you.

Questions and faults: [Issues](https://github.com/Claniel/duskshell/issues). What happens with your data: nothing, see [PRIVACY.md](PRIVACY.md).

## Building it yourself
Needs a Mac with Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```
xcodegen generate
open Dusk.xcodeproj
```

The parts that need no screen are tested anywhere:

```
swift test --package-path Core
swift test --package-path App/Logic
python3 Tools/check_texts.py
```

[SPEC.md](SPEC.md) says what it has to do, [DESIGN.md](DESIGN.md) how it looks and why, [NOTES.md](NOTES.md) is for whoever goes on working here.

## License
[Mozilla Public License 2.0](LICENSE). The font is JetBrains Mono (SIL Open Font License), the themes belong to their authors ([THEMES.md](THEMES.md)), the terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) (MIT), the connection is [SwiftNIO SSH](https://github.com/apple/swift-nio-ssh) (Apache 2.0). All licences are in the app, too.
