# Notes for whoever goes on

## Core (package `TerminalCore`)

### For the app
- `import TerminalCore`. Local package, path `Core`, product `TerminalCore`.
- The interface is the one in SPEC.md. `.connecting` is always the first event, `.closed` always the last one, then the stream ends. One object is one login. To connect again: `connection.again()`, or make a new one. Output can come before `.ready` (a greeting of the server).
- **Order of typing.** Do not start one `Task` per key, letters could overtake each other. Put the bytes into one `AsyncStream`, and let one task read it and call `send`.
- **Questions about the fingerprint** come as `.hostKey`. `question.isChanged` tells the two cases apart. Nothing about the person has been sent at that moment, not even the name. `answer(question, trust: false)` ends with `.hostKeyChanged` or `.hostKeyNotTrusted`.
- `KnownHostsFile(url:)` keeps the fingerprints, one object for the whole app. They are not secret.
- **Going to the background:** call `close()` when iOS says that the time is over (`expirationHandler` of the background task). Do not let iOS take the sockets away under a running connection. Keep the picture, and on return start `again()`. If the app was away only for a moment: `check()` finds out within four seconds whether the connection still lives.
- **Reconnecting:** `ReconnectPolicy`, a small value per open terminal. Tell it `.isReady()`, ask `decide(after:)` after each `.closed`, call `refresh()` when the app is in front again or the network is back.
- `.noInternet` is found by looking for any address on the device. `NWPathMonitor` of the app may know it earlier.
- **Keys:** `KeyBytes.special(.up, modifiers, applicationCursor:)` for keys, `KeyBytes.text(text, modifiers)` for letters while `ctrl` or `alt` is on; it knows the Cyrillic letters. An empty result means that this letter means nothing with `ctrl`. For a Bluetooth keyboard use the place of the key (`UIKey.keyCode`), not the letter.
- `ServerLine("ssh root@203.0.113.5 -p 2222")` for the address field, nil if there is no address in it.
- **Keep my work running:** `Server.keepWorkRunning`. Two terminals to the same server need two `sessionName`s, otherwise the second one takes over the first. The mouse is switched on in that session, so that a finger can scroll.
- **Second step at login** (a code from another device): give `SSHConnection` the closure `ask`. Without it such a login ends with `.moreStepsNeeded`.
- `SSHPrivateKey(comment:)` makes a key, `publicLine` is for the server, `openSSHText` is secret and only for the Keychain. `SSHPrivateKey(openSSH:passphrase:)` reads a pasted one; with a passphrase it takes up to a second, so not on the main thread.
- `connection.history()` reads what was typed on the server before: the file of the shell, through a second channel of the same login (`SSHDriver.ask`). `ShellHistory` holds the question and reads bash, zsh, fish and csh files. Nothing of it may be stored or logged. A server that allows only one channel gives `.notAllowed`. As long as something still comes it may take up to 48 seconds; if it stops in the middle nothing is shown, because the newest lines come last and would be missing. Shells write the file when they end (fish at once), so what was typed in a terminal that is still open is missing.
- `connection.typedBefore()` is the same history, every line as often as it was typed, for the suggestions. `sessions(of:)` reads `screen -ls` and `tmux ls`.
- **A shared `screen`:** `surroundings()` says what has our terminal, `fit(_:)` gives the session our size, `giveSizeBack(_:)` gives it to the one who came last of those who are still in. After a fit `screen` does not follow later changes, so it has to be told after each one that has settled.
- `connection.facts()` says what both sides have agreed on. `authorize(_:)` adds a public key on the server, `SSHConnection.problem(with:at:knownHosts:)` logs in with a key once, without a terminal, and says why it does not work.
- `PracticeConnection()` is the practice server. `cat a` and Tab completes the long file name, `stty size` prints rows and columns, `sleep 100` and `ping` run until Ctrl+C, `seq 1 300` gives something to scroll, `top` fills the screen and wants the mouse.

### How it works
- `SSHDriver` is one login and lives on one event loop. `SSHConnection` only hands work over to it. `EventQueue` is between the network and the screen: if the screen is slow, the server has to wait.
- swift-nio-ssh has no public way for "keyboard-interactive", for keep alive packets and for the reason why a server hangs up. `Wire` and `TappedCipher` add them through the public protocol `NIOSSHTransportProtection`: the library's own AES-GCM does the work, and the messages are looked at before and after it. No fork, no own encryption.
- While the keys of a connection are being renewed (some servers do it every hour), swift-nio-ssh 0.15.5 throws away what a channel wants to send: typed letters are lost, the test `renewedKeysLoseNothing` shows it. So `SSHDriver` holds letters and sizes back during that time. The messages that let the server go on sending would be lost in the same way (seen in the code of the library, not in a test, OpenSSH leaves almost no room for it), and the terminal would freeze. So `Wire` hands over one packet at a time.
- `KeyFileDecryption` (bcrypt, AES-256) is only for opening an own key file with a passphrase, because CryptoKit does not have these.

- **Everything that is asked next to the terminal** goes through `ServerScript`: run by `sh`, because the shell of the person may be fish or csh, so no single quotes, no exclamation marks and no line breaks inside. A sign stands before the answer, because a `.bashrc` may print something first.
- **How we know that we are in `screen`:** the question is a child of the same `sshd` process as the shell of our terminal. From that shell it goes down the processes that have a terminal, until one is `screen` and has the keyboard. On Linux from `/proc`, elsewhere from `ps`. That also finds a `screen` behind `sudo` or `su` with a terminal of its own, and one inside of our tmux. Behind `ssh` or `docker` it cannot be seen.
- **How it is fitted:** `screen -S 123. -X @at pts/3% fit`. `screen -X fit` alone acts on the terminal that joined last, whoever that is. `at pts/3%` names ours, `@` keeps `screen` from writing about it into our last row (since 4.1, before that it does for a moment). In a session in which our terminal is not, this does nothing, so if `/proc` does not show which one is ours, all are told. `pts/3` also means `pts/30`: if such a neighbour is in the same session nothing is done, and the menu offers the keys instead. Tried with 4.00.03, 4.01, 4.03.01, 4.09.00, 4.09.01 and 5.0.1.
- Giving the size back waits on the server, ten seconds at most, until our client is gone, because the connection may end meanwhile. If the network just breaks there is nobody who could do it: the others press Ctrl+A F.
- `Wire` reads the offers of both sides (KEXINIT). The first way of ours that the server knows too is the one in use, that is the rule of RFC 4253. The library asks for `ecdh-sha2-nistp384` first, so with OpenSSH that is what one gets, not Curve25519.
- A new channel that is asked for while the keys are being renewed would get lost too, so `ask` waits until then.
- Only a message that was decrypted and is genuine counts as a sign of life for the keep alive packets.

### What it cannot do
- Log in with RSA or ECDSA keys, only Ed25519.
- Talk to a server that offers neither `aes256-gcm@openssh.com` nor `aes128-gcm@openssh.com` (Dropbear on many routers, OpenSSH before 6.2), or only an RSA host key. The reason is then `.unsupported`.
- Recognise a server that has several host keys by another one than last time: it asks, as for a changed key. It always prefers Ed25519, so this happens when a server gets its first Ed25519 key.
- Ctrl+S from a Cyrillic letter. That is on purpose, it freezes a terminal.
- Real colours in `tmux` before 3.2, they become the nearest of 256.
- **Post-quantum key exchange** (`mlkem768x25519-sha256`, standard since OpenSSH 10). In swift-nio-ssh 0.15.5 the ways to exchange keys are a fixed list inside of the library (`supportedKeyExchangeImplementations`, the protocol behind it is internal), and the common secret always goes into the hash as a number, while this way wants it as a string. So it cannot be added from outside, only with a fork. ML-KEM itself would come from CryptoKit, on iPhones from iOS 26 on. Look again when the library has it. No implementation of our own.

### Tests
- `SharedScreenTests` put real people of different sizes into one real `screen`: a phone and two computers, one of which comes later. `ProtectionTests` add keys for people with bash, fish and csh, with a file whose last line has no end, and where `sshd` refuses.
- The tests for the history have users of their own on the test servers: a bash that ends writes its file, and tests run side by side.
- `Core/Tests/run.sh` runs everything on Linux, it needs only Docker. It builds two servers (OpenSSH 10 with tmux 3.5, OpenSSH 6.6 with tmux 1.8), in a network of their own and without open ports, and removes them at the end. `KEEP=1` leaves them for the next run. `swift test` alone skips the tests that need a server. At the end one test runs in a container without any network, like a phone in flight mode.
- The fixtures: `xterm.txt` is a recording of what a real xterm sends for every key, `keys.txt` was written by `ssh-keygen`.

### Careful
- The oldest iPhone system here is iOS 17. Linux compiles newer functions without a word, only the build on the Mac notices them.

## App

### How it is put together
- `project.yml` makes the project (XcodeGen). `App/Logic` is a package without a screen: colours, themes, key row and panel, saved commands, search, two fingers, marking, wheel, pasting, with tests. `App/Sources` is the app. `App/UITests` press like a finger.
- `Session` is one terminal: connection, connecting again. `SessionManager` holds all of them, the background, which one is looked at (`current`, nil: the lists), and the one sheet that can lie above everything (`wanted`; the questions of a server come by themselves). `TerminalController` lays out terminal, horizon and what lies below.
- **From a card to a terminal.** A tap makes a `Session` and starts it while the list stays (`awaited`). Its terminal gets the size of the last one, so the server hears the right number of rows at once. `.open` shows it. A session that was never open (`wasOpen`) exists only on its card, with the reason if it failed, and is forgotten when the app comes back from the background. Several terminals on one server have a `number`, with tmux each has its own session (`phone_2`).
- **The small bars** (`PillBar`) are a SwiftUI menu above the terminal, 16 points high, but 38 points can be hit. A drag on them steps to the neighbour. On phones with a camera in the screen they go 8 points up (`rise`), because the system leaves more room there than the clock needs. The swipe from the left edge is a `UIScreenEdgePanGestureRecognizer` of `TerminalController`, on the window because the view itself moves, `RootView` moves the whole terminal with it. Two fingers: `TwoFingers` decides once whether they mean the size or the side.
- **The panel** (`Panel.swift`, SwiftUI, only the keys are UIKit in `KeyGridView`) lies in the stack of `TerminalController`, below the bar with the tabs, which takes the place of the key row. `KeyboardRoom` remembers how high the keyboard was, upright and lying. On the way there the panel is laid out behind the keyboard, which then slides away. On the way back it stays until `keyboardDidShow` (`isArriving`), otherwise the row would fall down and come up again.
- **Searching in the history** needs the keyboard, so the panel rises above it (`isRaised`) and covers a part of the text. The text itself keeps its size, the server is not told anything.
- **Themes:** `Theme` has the published colours, `Look` what is mixed from them for everything around the text. UIKit views have `look` or `paint(_:)`, SwiftUI reads `\.look` or `AppSettings.shared.look`. The lists always wear `Palette`. A light theme changes `preferredColorScheme` of the root while a terminal is in front, that is for the clock and the battery.
- **The note of the first time** (`FirstNote`) leaves with the first touch of the bars. A `TapGesture` on a SwiftUI `Menu` is not enough: on iOS 26 the menu often opens before the tap is told. The tip of the note lies on the bars, so everything of it but the cross lets the finger through. Without that iOS 17 did not open the menu.
- **The tabs** (`EvenRoom` in `Panel.swift`) give every word the same room to its left and right, not every tab the same width. So a short one like Keys does not look lost and a long one like Commands does not touch its neighbour.
- `UIPasteControl` cannot change its colours, `PasteCap` makes a new one for each theme. If its sign does not fit (a key below 38 points, or very big system letters), iOS draws an empty square instead, so it never gets smaller and is only drawn smaller.
- **Suggestions.** Everything that is sent goes through `Session.send`, so `Suggester` sees it first. `TypedLine` follows the letters, but only behind a row that ends like the prompt of a shell (`ShellPrompt`), and a line counts only as long as the screen shows exactly the prompt and these letters. Letters that do not appear are forgotten after two seconds. So a password is not even collected at its question, and never matched anywhere else. After Tab the longer line from the screen is taken. Any key that is not followed (arrows, Ctrl+R) ends it until the next prompt.
- What `Suggester` knows lives in memory as long as the terminal: the history (asked for once, when somebody begins to type), what was typed here, and for some seconds the names of running sessions. Commands that look as if they held a password (`SecretWords`) never become a suggestion.
- **Where they are.** `ChipsView` lies over the last rows of the text, directly above the key row. If the cursor is down there, the terminal is moved up by whole rows (`ChipRoom.lift`), its frame keeps its size, so the server hears nothing. It stays up until there is room again, somebody reads older text, or a program takes the whole screen.
- In `screen` and `tmux` the terminal is always in the mode for the whole screen. Suggestions only come there because `ScreenFitter` knows from the server which of the two it is.
- **`ScreenFitter`** looks through the output for signs that something has changed (`ScreenSigns`: `screen` begins with `ESC [!p`). They are only a reason to ask the server, never an answer. It fits after joining, 0.35 seconds after a new size, and after Ctrl+A and another key, because another window has its own size. What happens inside of tmux leaves no sign, there Return in a row with the word `screen` is the reason to ask.
- **A key instead of the password** (`KeyChange`): the key has `madeFor`, so a second try takes the same one. The saved server keeps its password in the Keychain (`keepsPassword`), because the password key for `sudo` needs it and nobody should be locked out.
- **The paste key in the row** comes by itself and only when something was copied since the app was last left (`knownClipboard`, a number, never the text). It covers `^C`, so it leaves after pasting. The one in the panel is always there.
- The name of the app stands in `project.yml` (`APP_NAME`) and nowhere else in the app.
- The app speaks only English, on every phone, and offers iOS no other language. Every text goes through `T("…")`. `Tools/check_texts.py` finds letters that are not English, long dashes, and translations that somebody has put back. In the terminal every language works, tests type Cyrillic there.
- `DuskTerminalView` keeps the taps of SwiftTerm out (`addGestureRecognizer`) and decides itself. Only its scrolling through the history is used.
- While something is marked, `Session` takes no output, so nothing moves under the finger, also in programs that draw all the time. The server waits meanwhile. Every key, every tap and every copy ends it.
- The terminal always has the focus. While one reads, its `inputView` is an empty view: no keyboard on the screen, but one with Bluetooth goes on working.
- The handles of the marked text are long presses of length zero, not swipes. A swipe only begins after ten points, and the end would lag behind the finger.
- One turn of the wheel for 2.5 rows of finger movement. tmux scrolls five rows for a turn, the first one only opens its history, so the text follows the finger closely.
- `-ui-test`, `-empty`, `-sample` and `-many` only exist in test builds. `-knowsPills "<true/>"` switches off the note of the first time, the tests do that.
- On a lying iPad iOS 26.2 tells the upper edge of the keyboard 17 points too low, both in the layout guide and in the notification. `keepClearOfTheRim` leaves that much room.
- `StateStrip` tells its height itself (`onHeight`). Asking the hosting controller for it gave the height of the words before, now and then.
- **A Mac at GitHub can be overloaded.** Measured while a login stood still: a load of 217 to 305 on 3 cores, `sudo` needed more than 20 seconds, and the `sshd` that had taken the call was still starting after 8. The question about the fingerprint then comes after 12 to 36 seconds, so the tests wait 40 for the first answer of the server. Another trace of the same: while tmux asks what kind of terminal this is, the answers come after its limit of 5 seconds, tmux types them into the shell (`65;1;2;6…`), and bash takes the next line for a search. It looks like a lost line in `test3_LeavingAndComingBack`.
- On the simulator of iOS 17.5 the app sometimes ends in the middle of a test. All three reports say the same: the tool of Apple that reads the screen for the test (`XCTAutomationSupport`) writes so much into the log that the system stops it, and then falls over its own message (`runtime_issue_os_log_fault_callback`, `strcmp` with nothing). No line of the app is in it, and without a test it is not loaded. `testC_TwentyTimesThereAndBack` goes from the list to the terminal and back twenty times, that passes on iOS 17.5 and 26. The tests switch the log off (`OS_ACTIVITY_MODE`). `Tools/ci/test.sh` keeps the report of every crash.
- On iOS 18 a tap by a test goes to what lies on top. If a field is behind the button at the bottom of the form, a test has to scroll first, or use Return, which leads from field to field.

### SwiftTerm 1.99.6, what to know
- F12 of a Bluetooth keyboard sends nothing, and Ctrl with a Cyrillic keyboard neither. `HardwareKeys` does both.
- `scrolled` is not called when a finger scrolls, `contentOffset` is watched instead.
- It draws small blue handles of its own, switched off with a clear colour.
- The end of a marking is exclusive, except in the last column.

### Tests on a simulator
Started by hand: Actions, iPhone. `what`: build, test, ipa, or several (`test ipa`). `only`: single tests. `phones`: small middle big pad, old (iOS 18), oldest (iOS 17); each one is a job of its own, `big+pad` is one job for both (better when GitHub has few Macs free). A phone with all tests takes 15 to 25 minutes. If GitHub has no Mac for a quarter of an hour, it gives the job up, then start it again. A real `sshd` with tmux runs next to the simulator, only for the tests. The pictures are in the artifact with the name of the phone, look at every one of them. For the shared `screen` `Tools/ci/control.py` plays somebody with a window of 200 letters by 50 rows; the `screen` of macOS is 4.00.03, the oldest one that is still around.

### Runs for 0.2 (branch new-look)
| Run | Commit | What | Result |
|---|---|---|---|
| 51723394880 | f6cc471 | build | green at once |
| 51723799670 | f6cc471 | middle, small, all tests | small got no Mac. middle: the tests found the wrong element, its name was also that of a symbol |
| 51728398950 | a2e40b3 | middle, A and D | all passed but one, a fault of the test. Twenty times there and back: passed |
| 51733875813 | 842c351 | small, middle, pad | 46 of 51 passed. The note of the first time stayed (3 times), a fault of the test for the themes, and one Mac that stood still for 24 seconds while connecting again |
| 51738384300 | e152948 | middle, oldest, ten tests | middle: all passed. oldest: twenty times there and back passed, the note kept the menu from opening, one crash inside of the test tool. small and ipa got no Mac |
| 51744728410 | bb82840 | middle, oldest, all tests, ipa | middle: 26 of 26. oldest: 23 of 26, the note again and two crashes inside of the test tool. ipa: built. small got no Mac |
| 51751140545 | 636e0ef | oldest, small, all tests | oldest: 25 of 26, a Mac stood still while a command was held. small: 25 of 26, the test for the themes tapped while the list still ran. No crash any more. pad and ipa got no Mac |
| 51756175916 | 4943668 | pad, middle, all tests | pad: 26 of 26. middle: 25 of 26, once a swipe from the edge right after a small one was not seen, so it moved to the window |
| 51763021010 | cb09e5b | middle, small, all tests, ipa | middle: 26 of 26. small: 25 of 26, the question about the fingerprint did not come within 10 seconds. ipa: built. old got no Mac |
| 51768926923, 51774082505, 51777173957, 51782748531 | 9969082 to 4dcfbe1 | only that question, 16 or 20 times, with a look at both ends | it always comes, but the `sshd` on an overloaded Mac needs up to half a minute to start. Nothing to change in the app, the helpers for this are gone again |
| 51786542251 | 4ac4389 | old (iOS 18), pad, all tests, ipa | old: 26 of 26. pad: 26 of 26. ipa: built. small got no Mac |
| 51799582945 | 19d0feb | small, oldest, all tests, ipa | small: 26 of 26. oldest: 26 of 26. ipa: built |

### Runs for 1.0.0 (2) (branch suggestions-and-fit)
| Run | Commit | What | Result |
|---|---|---|---|
| 51992839107 | ae6f23e | build | got no Mac |
| 51994383138 | 8d6ce36 | middle, big on macOS 15, the six new tests | five passed on both. The big window for the shared `screen` did not come up, a fault of the helper: `screen` cannot open its terminal behind `sudo` on a Mac |
| 52000096821 | 9baf660 | small, middle, big on macOS 15, four new tests | all passed, the shared `screen` (4.00.03 of macOS) too |
| 52002306250 | 9baf660 | all phones, all tests, ipa | middle, pad, old: 32 of 32. small: 30 of 32, one tap on the arrow to the end and the first typed line were lost on a slow Mac. ipa: built. big and oldest got no Mac |
| 52009601437 | 59dee32 | small, big, oldest, all tests | small and big got no Mac, on the third one Homebrew did not start. It is asked again now |
| 52011462155 | 0b5b40e | small and big on macOS 15, oldest, all tests | small, big: 32 of 32. oldest: 31 of 32, one login stood still after the question about the fingerprint. The menu had become too high for the screen with its two new lines, so it is shorter now |
| 52017742389 | bced5ee | middle, small on macOS 15, big, oldest, all tests, ipa | small: 32 of 32. middle: 31 of 32, once the simulator could not end the app. ipa: built. big and oldest got no Mac |
| 52022713861 | 3209801 | middle, big on macOS 15, oldest, all tests, ipa | middle and big: 32 of 32. oldest and ipa got no Mac |
| 52027909471 | 3209801 | oldest, all tests, ipa | oldest: 32 of 32. ipa: built |

### Later
- A `screen` on a server behind the first one: only by hand with its keys.
- If the network breaks inside of a shared `screen`, the others keep the size of the phone until one of them presses Ctrl+A F.
- On iOS 17 a key that was just made has no check mark in the list of keys. It is chosen all the same.
- RSA and ECDSA keys, and servers without AES-GCM. Both need work in `Core` below the library.
- Marking in tmux and in programs that fill the screen reaches only as far as the visible page.
- On the iPad the letters could begin bigger.
- Try it on real phones with VoiceOver, with a Bluetooth keyboard and with a slow mobile network.
