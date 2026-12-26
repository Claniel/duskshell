# App Store text, version 1.0.0

Each block is one field in App Store Connect, ready to copy. The limits are Apple's.

## Name (30)
```
Duskshell
```

## Subtitle (30)
```
SSH terminal with all the keys
```

## Promotional text (170)
```
A calm, dark SSH terminal for iPhone and iPad. Save a server once, tap it, and work. No ads, no account, no tracking.
```

## Keywords (100)
```
linux,server,console,tmux,bash,zsh,command,line,remote,sysadmin,devops,unix,vps,cli,ed25519,root
```

## Description (4000)
```
Duskshell is a calm, dark SSH terminal for iPhone and iPad. Save a server once, tap it, and work.

ALL THE KEYS YOU NEED
A row above the keyboard has esc, tab, ctrl, alt, signs and arrows, and you can arrange it your way. One button opens a panel with the rest, including F1 to F12. Tap ctrl once for the next key, or twice to keep it on. It works with a Cyrillic keyboard too.

MADE FOR FINGERS
• Double tap the text for Tab.
• Hold to mark text, adjust it with two handles, and copy. Wrapped lines are copied as one.
• Scroll with one finger, also in tmux, htop and less.
• Use two fingers to change the text size or move to the next terminal.
• Hide the keyboard and read on the whole screen.

LESS TYPING
Up to three suggestions appear above the keys while you type a command: running screen and tmux sessions, your saved commands, and what was typed on the server before. A tap writes the rest of the line. Return is up to you.

COMMANDS AND HISTORY
Save the commands you use often and type them with one tap. Search what was typed on the server before, in bash, zsh or fish.

SHARED SCREEN SESSIONS THAT FIT
Join with screen -x while someone has a big window open, and the session takes the size of your phone. When you leave it, the others get their size back.

PICK UP WHERE YOU LEFT OFF
iOS ends connections shortly after you leave an app. Duskshell connects again when you return. Turn on "Keep my work running" and your programs continue on the server while you are away. This needs tmux on the server.

CAREFUL WITH YOUR SECRETS
• Connections to your servers are encrypted, and one screen shows how.
• Switch from a password to a key in one step.
• Passwords and private keys are kept in the Keychain of this device and are in no backup.
• You see the fingerprint of a server on your first visit. If it ever changes, Duskshell warns you before you log in.
• You can lock the app with Face ID or Touch ID.
• One key types your saved password for sudo, after Face ID, Touch ID or your passcode.

27 THEMES
Dusk, Tokyo Night, Catppuccin, Rosé Pine, Everforest, Kanagawa, Flexoki, Ayu, Night Owl, Solarized, Gruvbox, Nord, Dracula and more, dark and light.

TRY IT WITHOUT A SERVER
A practice server is built in and works without a network.

PRIVATE AND OPEN
No ads, no account, no tracking. Duskshell collects no data, and its source code is public.

GOOD TO KNOW
• Log in with a password or an Ed25519 key. The app can make a key for you, or you can paste your own. RSA and ECDSA keys are not supported yet.
• The server must support AES-GCM encryption. Very old servers and some small routers do not.
• Copying files and forwarding ports are not included.
```

## Links and category
| Field | Value |
|---|---|
| Support URL | https://github.com/Claniel/duskshell/issues |
| Marketing URL | https://github.com/Claniel/duskshell |
| Privacy policy URL | https://github.com/Claniel/duskshell/blob/main/PRIVACY.md |
| Main category | Developer Tools |
| Second category | Utilities |
| App privacy | Data Not Collected |

## Notes for the reviewer (4000)
```
Duskshell is an SSH client. You can review it without a server or an account:

1. On the Servers screen, tap "Try it without a server". This opens a built-in practice server that needs no network.
2. Type "help" to see the commands. "ls", "cat notes.txt" and "top" are good ones to try.
3. Type "cat a" and double tap the text. This sends Tab, which completes the long file name.
4. Tap the button with four squares above the keyboard to open the panel with Keys, Commands, History and Themes.
5. Hold a word to mark and copy it.
6. Type "screen -x" and tap a suggestion above the keys. It only writes the text.

Local network: iOS may ask for this permission when the user connects to a server in their own network. The practice server does not need it.

Face ID: used for the optional app lock, and before the app types a saved password.

The app connects only to servers that the user enters. We run no server and collect no data.
```

## Screenshots
`App/UITests/D_StorePictures.swift` takes them. Suggested order: typing (1), keys (2), list (5), history (8), themes (9), marking (3), reading (4). App Store Connect shows the sizes it accepts for iPhone and iPad.

## The account holder decides
- **Seller and copyright:** the name that is shown in the store.
- **Price and countries.**
- **Contact for the reviewer:** name, phone and email. Enter them only in App Store Connect, this file is public.
- **Age rating:** answer Apple's questions.
- **Encryption:** the app encrypts with SSH, through SwiftNIO SSH and Swift Crypto. It also has its own bcrypt and AES-256 code, only for opening a key file with a passphrase. Answer Apple's export questions with this in mind. `ITSAppUsesNonExemptEncryption` is not set in `project.yml` until this is decided.
