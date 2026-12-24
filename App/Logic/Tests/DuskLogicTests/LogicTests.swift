import Testing
@testable import DuskLogic

@Suite struct Colours {
    @Test func everyTextIsReadable() {
        for pair in Palette.textOnGround {
            let contrast = pair.text.contrast(to: pair.ground)
            #expect(contrast >= 4.5, "\(pair.name): \(contrast)")
        }
        for (number, tone) in Palette.ansi.enumerated() where number > 0 {
            #expect(tone.contrast(to: Palette.sky) >= 4.5, "terminal colour \(number)")
        }
    }

    @Test func contrastIsWhatWCAGSays() {
        #expect(abs(Tone(0x000000).contrast(to: Tone(0xFFFFFF)) - 21) < 0.001)
        #expect(abs(Tone(0x777777).contrast(to: Tone(0xFFFFFF)) - 4.48) < 0.01)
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
        #expect(KeyRow.standard.prefix(12).map(\.label) == ["esc", "tab", "ctrl", "alt", "↑", "↓", "←", "→", "|", "/", "-", "~"])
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
        let labels = Set((KeyPanel.combinations + KeyPanel.navigation + KeyPanel.symbols + KeyPanel.functions).map(\.label))
        for wanted in ["^C", "^D", "^Z", "^R", "^L", "^A", "^E", "^W", "^U", "Home", "End", "PgUp", "PgDn", "Ins", "Del"]
            + (1...12).map({ "F\($0)" }) + "{}[]<>$&*;:'\"\\".map(String.init) {
            #expect(labels.contains(wanted), "\(wanted)")
        }
    }

    @Test func textKeysSendTheirLabel() {
        #expect(KeyID.pipe.kind == .text("|"))
        #expect(KeyID.controlC.kind == .control("c"))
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
