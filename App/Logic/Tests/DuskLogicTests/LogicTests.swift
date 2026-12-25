import Testing
@testable import DuskLogic

@Suite struct Colours {
    @Test func everyTextIsReadable() {
        for pair in Palette.textOnGround {
            let contrast = pair.text.contrast(to: pair.ground)
            #expect(contrast >= 4.5, "\(pair.name): \(contrast)")
        }
        for (number, tone) in Palette.ansi.enumerated() where number > 0 {
            #expect(tone.contrast(to: Palette.night) >= 4.5, "terminal colour \(number)")
        }
    }

    @Test func keysAndCardsAreOnlyALittleLighter() {
        for tone in [Palette.card, Palette.key] {
            let step = tone.contrast(to: Palette.night)
            #expect(step > 1.1 && step < 1.4, "\(step)")
        }
    }

    @Test func mixingAndLifting() {
        #expect(Tone(0x000000).mixed(with: Tone(0xFFFFFF), 0.5) == Tone(0x808080))
        #expect(Tone(0x102030).mixed(with: Tone(0x405060), 0) == Tone(0x102030))
        // Good enough stays exactly as it is.
        #expect(Tone(0xEFE8DD).readable(on: [Palette.night]) == Tone(0xEFE8DD))
        let light = Tone(0xD0A215).readable(on: [Tone(0xFFFCF0)]), dark = Tone(0x205EA6).readable(on: [Tone(0x100F0F)])
        #expect(light.contrast(to: Tone(0xFFFCF0)) >= 4.5 && light.luminance < Tone(0xD0A215).luminance)
        #expect(dark.contrast(to: Tone(0x100F0F)) >= 4.5 && dark.luminance > Tone(0x205EA6).luminance)
    }

    @Test func everyNewServerGetsAnotherTile() {
        var taken: [Int] = []
        for _ in Palette.tiles { taken.append(Tiles.next(taken: taken)) }
        #expect(Set(taken).count == Palette.tiles.count)
        #expect(Tiles.next(taken: taken) == 0)
        #expect(Tiles.next(taken: [0, 2, 99, -1]) == 1)
    }

    @Test func contrastIsWhatWCAGSays() {
        #expect(abs(Tone(0x000000).contrast(to: Tone(0xFFFFFF)) - 21) < 0.001)
        #expect(abs(Tone(0x777777).contrast(to: Tone(0xFFFFFF)) - 4.48) < 0.01)
    }
}

@Suite struct Themes {
    @Test func thereIsOneForEverybody() {
        #expect(Theme.all.first == Theme.dusk)
        #expect(Theme.all.count >= 20)
        #expect(Theme.all.count % 3 == 0, "the last row of three is not full")
        #expect(Set(Theme.all.map(\.id)).count == Theme.all.count)
        #expect(Set(Theme.all.map(\.name)).count == Theme.all.count)
        #expect(Theme.all.filter { !$0.isDark }.count >= 8)
        #expect(Set(Theme.all.map(\.source)) == Set(Theme.Source.allCases))
        #expect(Theme.named("nord").name == "Nord")
        #expect(Theme.named("from a newer version") == .dusk)
    }

    @Test(arguments: Theme.all) func everythingAroundTheTextIsReadable(_ theme: Theme) {
        for pair in theme.look.textOnGround {
            let contrast = pair.text.contrast(to: pair.ground)
            #expect(contrast >= 4.5, "\(theme.name), \(pair.name): \(contrast)")
        }
        #expect(theme.isDark == (theme.ground.luminance < 0.2))
        #expect(theme.ansi.count == 16)
        // What is chosen has to stand out from what is not, and both from the ground.
        #expect(theme.look.pressed.contrast(to: theme.look.raised) > 1.1, "\(theme.name)")
        #expect(theme.look.key.contrast(to: theme.ground) > 1.06, "\(theme.name)")
    }

    /// The terminal lifts faint colours in the same way, to the same measure.
    @Test(arguments: Theme.all) func theTextCanBeLifted(_ theme: Theme) {
        for tone in theme.ansi + [theme.text] {
            #expect(tone.readable(on: [theme.ground]).contrast(to: theme.ground) >= 4.5, "\(theme.name)")
        }
        #expect(theme.textOnMarked.contrast(to: theme.marked) >= 4.5, "\(theme.name)")
        #expect(theme.letterOnCursor.contrast(to: theme.cursor) >= 4.5, "\(theme.name)")
        #expect(theme.cursor.contrast(to: theme.ground) >= 2, "the cursor of \(theme.name) can hardly be seen")
    }

    /// Our own ones need no lifting.
    @Test(arguments: Theme.all.filter { $0.source == .own }) func ownThemesAreReadableAsTheyAre(_ theme: Theme) {
        for (number, tone) in theme.ansi.enumerated() where number > 0 {
            #expect(tone.contrast(to: theme.ground) >= 4.5, "\(theme.name), colour \(number)")
        }
        #expect(theme.text.contrast(to: theme.ground) >= 7)
    }
}

@Suite struct Commands {
    @Test func savesChangesAndDeletes() {
        var book = CommandBook()
        let isEmptySaved = book.save(SavedCommand(text: " \n "))
        #expect(!isEmptySaved)
        book.save(SavedCommand(name: " Update ", text: "  sudo apt update\n"))
        book.save(SavedCommand(text: "uptime"))
        #expect(book.commands.map(\.text) == ["sudo apt update", "uptime"])
        #expect(book.commands[0].name == "Update")
        var first = book.commands[0]
        first.text = "sudo apt upgrade"
        book.save(first)
        #expect(book.commands.map(\.text) == ["sudo apt upgrade", "uptime"])
        book.delete(first.id)
        #expect(book.commands.map(\.text) == ["uptime"])
    }

    @Test func survivesTheFile() {
        var book = CommandBook()
        book.save(SavedCommand(name: "Здравей", text: "echo \"Здравей\" | wc -m"))
        #expect(CommandBook(file: book.file) == book)
        #expect(CommandBook(file: .init("nonsense".utf8)).commands.isEmpty)
        let half = "[{\"id\":\"nothing\"},{\"id\":\"6BA7B810-9DAD-11D1-80B4-00C04FD430C8\",\"name\":\"\",\"text\":\"ls\"}]"
        #expect(CommandBook(file: .init(half.utf8)).commands.map(\.text) == ["ls"])
    }

    @Test func search() {
        #expect(Search.finds("", in: ["anything"]))
        #expect(Search.finds("WEB", in: ["Web server", "root@203.0.113.5"]))
        #expect(Search.finds("root web", in: ["Web server", "root@203.0.113.5"]))
        #expect(!Search.finds("root mail", in: ["Web server", "root@203.0.113.5"]))
        #expect(Search.finds("сървър", in: ["Моят СЪРВЪР"]))
        // Other letters are other letters, also when they look alike.
        #expect(!Search.finds("и", in: ["й"]))
    }

    @Test func passwordQuestions() {
        for line in ["[sudo] password for ina: ", "Password:", "root@203.0.113.5's password: ", "Enter passphrase for key '/home/ina/.ssh/id': ",
            "[sudo] парола за ina: ", "Mot de passe :", "请输入密码："] {
            #expect(PasswordQuestion.isAsked(in: line), "\(line)")
        }
        for line in ["", "root@web:~# ", "ina@web:~$ cat password.txt", "ina@web:~/passwords$ ", "Sorry, try again.", "$ passwd", "name:"] {
            #expect(!PasswordQuestion.isAsked(in: line), "\(line)")
        }
    }
}

@Suite struct Fingers {
    @Test func twoFingersMeanOneThing() {
        var size = TwoFingers()
        size.move(x: 10, y: 2, scale: 1.05)
        #expect(size.meaning == .open)
        size.move(x: 20, y: 2, scale: 1.2)
        #expect(size.meaning == .size)
        size.move(x: 200, y: 2, scale: 1.2)
        #expect(size.meaning == .size)
        #expect(size.step(x: 200, velocity: 2000, width: 400) == 0)

        var side = TwoFingers()
        side.move(x: -40, y: 6, scale: 1.04)
        #expect(side.meaning == .side)
        side.move(x: -140, y: 6, scale: 1.5)
        #expect(side.meaning == .side)
        #expect(side.step(x: -140, velocity: 0, width: 400) == 1)
        #expect(side.step(x: 140, velocity: 0, width: 400) == -1)
        #expect(side.step(x: -40, velocity: -900, width: 400) == 1)
        // Pulled out and pushed back again: they have changed their mind.
        #expect(side.step(x: -40, velocity: 900, width: 400) == 0)
        #expect(side.step(x: -40, velocity: 0, width: 400) == 0)

        var scrolls = TwoFingers()
        scrolls.move(x: 40, y: 80, scale: 1)
        #expect(scrolls.meaning == .open)
    }

    @Test func thePanelIsAsHighAsTheKeyboardWas() {
        var room = KeyboardRoom()
        let guess = room.height(width: 402, window: 874, bottom: 34)
        #expect(guess > 300 && guess < 360)
        room.saw(336, width: 402, window: 874)
        room.saw(200, width: 874, window: 402)
        #expect(room.height(width: 402, window: 874, bottom: 34) == 336)
        #expect(room.height(width: 874, window: 402, bottom: 21) == 200)
        // Only the bar of a Bluetooth keyboard, or something that covers everything.
        room.saw(69, width: 402, window: 874)
        room.saw(800, width: 402, window: 874)
        #expect(room.height(width: 402, window: 874, bottom: 34) == 336)
        #expect(KeyboardRoom(stored: room.stored) == room)
        #expect(KeyboardRoom(stored: "nonsense") == KeyboardRoom())
        #expect(KeyboardRoom(stored: "9999 1") == KeyboardRoom())
    }
}

@Suite struct Keys {
    @Test func stickyKeyHasThreeStates() {
        var key = StickyKey.off
        key.tap(); #expect(key == .once)
        key.used(); #expect(key == .off)
        key.tap(); key.tap(); #expect(key == .locked)
        key.used(); #expect(key == .locked)
        key.tap(); #expect(key == .off)
    }

    @Test func rowBeginsAsPromised() {
        #expect(KeyRow.standard.prefix(12).map(\.label) == ["esc", "tab", "ctrl", "alt", "/", "|", "~", "-", "^C", "paste", "↑", "↓"])
        #expect(Set(KeyRow.standard).count == KeyRow.standard.count)
    }

    @Test func rowSurvivesStoring() {
        var row = KeyRow()
        row.remove(.tab)
        row.move(from: 0, to: 3)
        row.add(.f5)
        #expect(KeyRow(stored: row.stored) == row)
        #expect(row.keys.prefix(3) == [.ctrl, .alt, .esc])
        #expect(row.unused.contains(.tab))
        #expect(!row.unused.contains(.f5))
    }

    @Test func nonsenseGivesTheStandardRow() {
        #expect(KeyRow(stored: "").keys == KeyRow.standard)
        #expect(KeyRow(stored: "nothing,at all").keys == KeyRow.standard)
        #expect(KeyRow(stored: "esc,warp,esc,tab").keys == [.esc, .tab])
    }

    @Test func lastKeyStays() {
        var row = KeyRow(keys: [.esc])
        row.remove(.esc)
        #expect(row.keys == [.esc])
        row.move(from: 4, to: 0)
        #expect(row.keys == [.esc])
    }

    @Test func panelHasEverythingThatWasAskedFor() {
        let labels = KeyPanel.groups.flatMap { $0 }.map(\.label)
        for wanted in ["^C", "^D", "^Z", "^R", "^L", "^A", "^E", "^W", "^U", "^K", "^G", "^N", "^P", "^S", "^X"]
            + ["Home", "End", "PgUp", "PgDn", "Ins", "Del", "esc", "tab", "ctrl", "alt", "⇧tab", "↑", "↓", "←", "→", "paste"]
            + (1...12).map({ "F\($0)" }) + "{}[]<>()$&*;:'\"`\\/|~-_=+#@%^!?".map(String.init) {
            #expect(labels.contains(wanted), "\(wanted)")
        }
        // Every key there is, each one once.
        #expect(Set(labels).count == labels.count)
        #expect(Set(KeyPanel.groups.flatMap { $0 }) == Set(KeyID.allCases))
    }

    @Test func panelIsEven() {
        #expect(KeyPanel.groups.allSatisfy { $0.count == 4 })
        for width in [320.0, 402, 700, 1376] {
            let rows = KeyPanel.rows(width: width)
            #expect(rows.allSatisfy { $0.count == KeyPanel.groupsInARow(width: width) })
            #expect(rows.flatMap { $0 } == KeyPanel.groups)
        }
        #expect(KeyPanel.rows(width: 402).count == 10)
        #expect(KeyPanel.rows(width: 874).count == 5)
    }

    @Test func textKeysSendTheirLabel() {
        #expect(KeyID.pipe.kind == .text("|"))
        #expect(KeyID.controlC.kind == .control("c"))
        #expect(KeyID.controlX.label == "^X")
        #expect(KeyID.paste.kind == .paste)
        #expect(KeyID.up.kind == .special)
        #expect(KeyID.f7.kind == .special)
    }
}

@Suite struct Wheel {
    @Test func slowMovementAddsUp() {
        var motion = WheelMotion(step: 30)
        #expect((0..<9).map { _ in motion.move(by: 10) }.reduce(0, +) == 3)
        #expect((0..<9).map { _ in motion.move(by: -10) }.reduce(0, +) == -3)
    }

    @Test func runsOnAndStops() {
        var motion = WheelMotion(step: 30)
        motion.release(velocity: 2000)
        var turns = 0, frames = 0
        while motion.isRunning, frames < 1000 { turns += motion.coast(for: 1 / 60); frames += 1 }
        #expect(turns > 10 && turns < 40)
        #expect(frames < 120)
        motion.release(velocity: 100)
        #expect(!motion.isRunning)
    }

    @Test func aFlickDoesNotFloodTheServer() {
        var motion = WheelMotion(step: 10)
        #expect(motion.move(by: 5000) == WheelMotion.mostTurnsPerFrame)
        #expect(motion.move(by: 0) == 0)
        motion.release(velocity: 90000)
        motion.begin()
        #expect(motion.coast(for: 1 / 60) == 0)
    }
}

@Suite struct MarkingText {
    func rows(_ lines: [String], width: Int = 20, continues: Set<Int> = []) -> [ScreenRow] {
        lines.enumerated().map { number, line in
            var cells = line.map(String.init)
            cells += Array(repeating: "", count: max(0, width - cells.count))
            return ScreenRow(cells: cells, continues: continues.contains(number))
        }
    }

    @Test func findsAWord() {
        let r = rows(["ls  /etc/hosts, now"])
        #expect(Marking.word(at: Spot(column: 6, row: 100), in: r, top: 100) == Marking(Spot(column: 4, row: 100), Spot(column: 13, row: 100)))
        #expect(Marking.word(at: Spot(column: 2, row: 100), in: r, top: 100) == nil)
        #expect(Marking.word(at: Spot(column: 19, row: 100), in: r, top: 100) == nil)
        #expect(Marking.word(at: Spot(column: 3, row: 7), in: r, top: 100) == nil)
    }

    @Test func leavesOutBracketsAndTheFullStop() {
        let r = rows(["(https://a.bg/x?y=1)."])
        let word = Marking.word(at: Spot(column: 5, row: 0), in: r, top: 0)
        #expect(word == Marking(Spot(column: 1, row: 0), Spot(column: 18, row: 0)))
        let s = rows(["done here."])
        #expect(Marking.word(at: Spot(column: 6, row: 0), in: s, top: 0) == Marking(Spot(column: 5, row: 0), Spot(column: 8, row: 0)))
    }

    @Test func aWordGoesOnInTheNextRow() {
        let r = rows(["cd /very/lo", "ng/path x"], width: 11, continues: [1])
        let word = Marking.word(at: Spot(column: 1, row: 1), in: r, top: 0)
        #expect(word == Marking(Spot(column: 3, row: 0), Spot(column: 6, row: 1)))
        let apart = rows(["cd /very/lo", "ng/path x"], width: 11)
        #expect(Marking.word(at: Spot(column: 1, row: 1), in: apart, top: 0)?.first == Spot(column: 0, row: 1))
    }

    @Test func cyrillicAndWideLetters() {
        let r = rows(["ехо Здравей!"])
        #expect(Marking.word(at: Spot(column: 5, row: 0), in: r, top: 0) == Marking(Spot(column: 4, row: 0), Spot(column: 10, row: 0)))
        let wide = [ScreenRow(cells: ["a", "日", "", "本", "", " ", "x"])]
        #expect(Marking.word(at: Spot(column: 4, row: 0), in: wide, top: 0) == Marking(Spot(column: 0, row: 0), Spot(column: 4, row: 0)))
    }

    @Test func handlesMayPassEachOther() {
        let m = Marking(Spot(column: 5, row: 2), Spot(column: 9, row: 2))
        let a = m.moving(.last, to: Spot(column: 1, row: 1))
        #expect(a.marking == Marking(Spot(column: 1, row: 1), Spot(column: 5, row: 2)))
        #expect(a.handle == .first)
        let b = a.marking.moving(a.handle, to: Spot(column: 0, row: 4))
        #expect(b.marking == Marking(Spot(column: 5, row: 2), Spot(column: 0, row: 4)))
        #expect(b.handle == .last)
    }
}

@Suite struct Names {
    @Test func everyEntryHasItsOwnSession() {
        #expect(SessionNames.free("phone", taken: []) == "phone")
        #expect(SessionNames.free("phone", taken: ["phone"]) == "phone-2")
        #expect(SessionNames.free("phone", taken: ["phone", "phone-2"]) == "phone-3")
        #expect(SessionNames.free("phone-2", taken: ["phone"]) == "phone-2")
    }
}

@Suite struct Paste {
    @Test func asksOnlyWhenSomethingWouldRun() {
        #expect(!Pasting.mustAsk("ls -la", bracketed: false))
        #expect(Pasting.mustAsk("ls\nrm x", bracketed: false))
        #expect(Pasting.mustAsk("ls\n", bracketed: false))
        #expect(!Pasting.mustAsk("ls\nrm x", bracketed: true))
        #expect(Pasting.lines(in: "a\nb\n") == 2)
        #expect(Pasting.lines(in: "") == 1)
        #expect(Pasting.lines(in: "a\r\nb") == 2)
    }

    @Test func nothingCanBreakOutOfTheBrackets() {
        let bytes = Pasting.bytes(for: "a\u{1B}[201~\nrm", bracketed: true)
        #expect(String(decoding: bytes, as: UTF8.self) == "\u{1B}[200~a[201~\rrm\u{1B}[201~")
        #expect(Pasting.bytes(for: "a\r\nя\t", bracketed: false) == Array("a\rя\t".utf8))
    }
}
