# Duskshell

A calm, dark SSH terminal for the iPhone. You save a server once, tap it, and work. No ads, no account, no tracking.

* What it has to do: [SPEC.md](SPEC.md)
* How it looks and why: [DESIGN.md](DESIGN.md)
* For whoever goes on working here: [NOTES.md](NOTES.md)

## Onto your own iPhone, without the App Store
The app is built without a signature. A small program on a computer signs it with your own Apple account and puts it onto the phone. A free Apple account is enough.

1. On GitHub: **Actions**, **iPhone**, **Run workflow**, `what: ipa`. After about ten minutes the finished run has the artifact `result`. In it lies `out/Duskshell-unsigned.ipa`.
2. On a computer (Windows or Mac) install a sideloading tool, for example [Sideloadly](https://sideloadly.io) or [AltStore](https://altstore.io).
3. Connect the iPhone with the cable, tap "Trust" on it.
4. Drag the `.ipa` into the tool, type your Apple account, start.
5. On the iPhone: **Settings, General, VPN & Device Management**, tap your account, **Trust**.
6. On the iPhone: **Settings, Privacy & Security, Developer Mode**, switch it on. The phone restarts.

With a free account the app works for **7 days**, then repeat step 4. Your servers stay. AltStore can do that by itself while the computer is in the same Wi-Fi. With the paid Apple Developer Program it is a year.

Use an Apple account for this that you would also trust to the tool. A second, free one made only for this is the careful way.

## Building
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

## License
[Mozilla Public License 2.0](LICENSE). The font is JetBrains Mono (SIL Open Font License), the terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) (MIT), the connection is [SwiftNIO SSH](https://github.com/apple/swift-nio-ssh) (Apache 2.0). All licences are in the app, too.
