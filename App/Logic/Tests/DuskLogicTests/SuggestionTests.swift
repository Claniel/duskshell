import Testing
@testable import DuskLogic

/// A very small terminal: it shows what comes back from the server.
private struct Glass {
    var rows = ["root@web:~# "]
    var width = 40
    var isFreeBelow = true

    mutating func echo(_ text: String) {
        for letter in text {
            if rows[rows.count - 1].count == width { rows.append("") }
            rows[rows.count - 1].append(letter)
        }
    }

    var atCursor: RowsAtCursor { RowsAtCursor(above: Array(rows.dropLast()), line: rows.last ?? "", isFreeBelow: isFreeBelow) }
}

@Suite struct TypedLines {
    private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

    @Test func promptsAreFound() {
        for prompt in [
            "root@web:~# ", "ina@web:/var/www$ ", "[root@web ~]# ", "me@mac ~ % ", "me@web ~> ", "❯ ", "➜  ~ ", "➜  site git:(main) ✗ ", "/ # ", "$ ",
            "sh-5.1$ ", "└─$ ", "web1% ", "25a6f348ed45% ", "% ", "(venv) root@web:~# ", "bash-5.2# ", "PS /root> ", "you@practice:~$ ",
        ] { #expect(ShellPrompt.isOne(prompt), "\(prompt)") }
    }

    @Test func everythingElseIsNotAPrompt() {
        for line in [
            "", "   ", "Password: ", "root@203.0.113.5's password: ", "[sudo] password for ina: ", "Парола: ", "Enter passphrase for key '/root/.ssh/id': ",
            "mysql> ", "MariaDB [(none)]> ", ">>> ", "> ", "sqlite> ", "mydb=# ", "mydb=> ", "mydb-# ", "Do you want to continue? [Y/n] ", "100%", "backup 45.3% ", ":", "/",
            "Verification code: ", "root@web:~# ls", "Password for me@example.org> ",
        ] { #expect(!ShellPrompt.isOne(line), "\(line)") }
    }

    @Test func aLineIsFollowedWhileTheScreenAgrees() {
        var line = TypedLine(), glass = Glass()
        #expect(line.sent(bytes("s"), rows: { glass.atCursor }) == nil)
        // Not on the screen yet.
        #expect(line.shown(in: glass.atCursor) == nil && line.waitsForEcho)
        glass.echo("s")
        #expect(line.shown(in: glass.atCursor) == "s" && !line.waitsForEcho)
        _ = line.sent(bytes("creen"), rows: { nil })
        glass.echo("cr")
        #expect(line.shown(in: glass.atCursor) == nil)
        glass.echo("een")
        #expect(line.shown(in: glass.atCursor) == "screen")
        _ = line.sent([0x7F], rows: { nil })
        #expect(line.shown(in: glass.atCursor) == nil)
        glass.rows[0].removeLast()
        #expect(line.shown(in: glass.atCursor) == "scree")
        _ = line.sent(bytes("n -ls"), rows: { nil })
        glass.echo("n -ls")
        #expect(line.shown(in: glass.atCursor) == "screen -ls")
        #expect(line.sent([0x0D], rows: { nil }) == "screen -ls")
        #expect(line.shown(in: glass.atCursor) == nil)
    }

    @Test func aLineMayGoOnInTheNextRows() {
        var line = TypedLine(), glass = Glass()
        let long = "docker compose -f /srv/web/compose.yml logs -f --tail 100 web database"
        _ = line.sent(bytes(long), rows: { glass.atCursor })
        glass.echo(long)
        #expect(glass.rows.count == 3)
        #expect(line.shown(in: glass.atCursor) == long)
        // The first of its rows has left the screen.
        glass.rows.removeFirst()
        #expect(line.shown(in: glass.atCursor) == nil)
    }

    @Test func aPasswordIsNeverTakenIn() {
        // At a question for a password nothing is even collected.
        var line = TypedLine(), glass = Glass(rows: ["[sudo] password for ina: "])
        _ = line.sent(bytes("hunter2"), rows: { glass.atCursor })
        #expect(!line.waitsForEcho && line == { var silent = TypedLine(); _ = silent.sent(bytes("x"), rows: { glass.atCursor }); return silent }())
        #expect(!String(reflecting: line).contains("hunter2"))
        #expect(line.sent([0x0D], rows: { nil }) == nil)

        // Something that looks like a shell but does not show what is typed: forgotten.
        glass = Glass(rows: ["vault$ "])
        _ = line.sent(bytes("hunter2"), rows: { glass.atCursor })
        #expect(line.shown(in: glass.atCursor) == nil && line.waitsForEcho)
        line.forget()
        #expect(!String(reflecting: line).contains("hunter2"))
        _ = line.sent(bytes("more"), rows: { glass.atCursor })
        #expect(!String(reflecting: line).contains("more"))
        #expect(line.sent([0x0D], rows: { nil }) == nil)

        // Little stars instead of letters.
        line = TypedLine()
        _ = line.sent(bytes("hunter2"), rows: { glass.atCursor })
        glass.echo("*******")
        #expect(line.shown(in: glass.atCursor) == nil)
        #expect(line.sent([0x0D], rows: { nil }) == nil)
    }

    @Test func aReturnBeforeTheEchoKeepsNothing() {
        var line = TypedLine(), glass = Glass()
        _ = line.sent(bytes("secret"), rows: { glass.atCursor })
        #expect(line.sent([0x0D], rows: { nil }) == nil)
        glass.echo("secret")
        #expect(line.shown(in: glass.atCursor) == nil)
    }

    @Test func tabMayWriteMore() {
        var line = TypedLine(), glass = Glass()
        _ = line.sent(bytes("cat a"), rows: { glass.atCursor })
        glass.echo("cat a")
        #expect(line.shown(in: glass.atCursor) == "cat a")
        // Without Tab more than what was typed is not our line.
        glass.echo("bc")
        #expect(line.shown(in: glass.atCursor) == nil)
        glass.rows[0].removeLast(2)
        _ = line.sent([0x09], rows: { nil })
        glass.echo("-very-long-name.txt ")
        #expect(line.shown(in: glass.atCursor) == "cat a-very-long-name.txt ")
        _ = line.sent(bytes("b"), rows: { nil })
        glass.echo("b")
        #expect(line.shown(in: glass.atCursor) == "cat a-very-long-name.txt b")
        // The shell lists the names and writes the line once more below them.
        _ = line.sent([0x09, 0x09], rows: { nil })
        glass.rows += ["b1.txt  b2.txt", "root@web:~# cat a-very-long-name.txt b"]
        #expect(line.shown(in: glass.atCursor) == "cat a-very-long-name.txt b")
    }

    @Test func arrowsAndOtherKeysEndIt() {
        for key in ["\u{1B}[A", "\u{1B}OA", "\u{1B}[D", "\u{1B}b", "\u{12}", "\u{19}", "\u{1B}[1;5C"] {
            var line = TypedLine(), glass = Glass()
            _ = line.sent(bytes("ls"), rows: { glass.atCursor })
            glass.echo("ls")
            #expect(line.shown(in: glass.atCursor) == "ls")
            _ = line.sent(bytes(key), rows: { nil })
            #expect(line.shown(in: glass.atCursor) == nil, "\(key.debugDescription)")
            // Behind something that is there already nothing begins.
            _ = line.sent(bytes("x"), rows: { glass.atCursor })
            glass.echo("x")
            #expect(line.shown(in: glass.atCursor) == nil, "\(key.debugDescription)")
        }
    }

    @Test func theAnswersOfTheTerminalAreNotKeys() {
        var line = TypedLine(), glass = Glass()
        _ = line.sent(bytes("ls"), rows: { glass.atCursor })
        for report in ["\u{1B}[?65;1;2;6c", "\u{1B}[>65;20;1c", "\u{1B}[12;40R", "\u{1B}[I", "\u{1B}[<0;3;4M", "\u{1B}[M !!", "\u{1B}P>|xterm\u{1B}\\", "\u{1B}]10;rgb:ff/ff/ff\u{7}", "\u{1B}[0n"] {
            _ = line.sent(bytes(report), rows: { nil })
        }
        glass.echo("ls")
        #expect(line.shown(in: glass.atCursor) == "ls")
    }

    @Test func pastedTextIsTypedToo() {
        var line = TypedLine(), glass = Glass()
        _ = line.sent(bytes("\u{1B}[200~cd /var\u{1B}[201~"), rows: { glass.atCursor })
        glass.echo("cd /var")
        #expect(line.shown(in: glass.atCursor) == "cd /var")
        // Several lines are not one command.
        line = TypedLine()
        glass = Glass()
        #expect(line.sent(bytes("\u{1B}[200~one\rtwo\u{1B}[201~"), rows: { glass.atCursor }) == nil)
    }

    @Test func emptyingTheLineBeginsAgain() {
        for key: UInt8 in [0x03, 0x15] {
            var line = TypedLine(), glass = Glass()
            _ = line.sent(bytes("nonsense"), rows: { glass.atCursor })
            _ = line.sent([key], rows: { nil })
            glass.rows = ["root@web:~# "]
            _ = line.sent(bytes("df"), rows: { glass.atCursor })
            glass.echo("df")
            #expect(line.shown(in: glass.atCursor) == "df")
        }
        var line = TypedLine(), glass = Glass()
        _ = line.sent(bytes("git status now"), rows: { glass.atCursor })
        _ = line.sent([0x17], rows: { nil })
        glass.echo("git status ")
        #expect(line.shown(in: glass.atCursor) == "git status ")
    }

    @Test func theFirstKeyOfScreenDoesNotDisturb() {
        var line = TypedLine(), glass = Glass()
        // Ctrl+A F, as one would press it, and then a command.
        _ = line.sent([0x01], rows: { glass.atCursor })
        _ = line.sent(bytes("F"), rows: { glass.atCursor })
        _ = line.sent(bytes("up"), rows: { glass.atCursor })
        glass.echo("up")
        #expect(line.shown(in: glass.atCursor) == "up")
    }

    @Test func nothingInsideOfAnEditor() {
        // vim in tmux: a line that looks like a prompt, but there is text below.
        var line = TypedLine(), glass = Glass()
        glass.isFreeBelow = false
        _ = line.sent(bytes("ls"), rows: { glass.atCursor })
        glass.echo("ls")
        #expect(line.shown(in: glass.atCursor) == nil)
    }

    @Test func cyrillicAndBigLetters() {
        var line = TypedLine(), glass = Glass(rows: ["ina@web:~$ "])
        _ = line.sent(bytes("echo Здравей 🌇"), rows: { glass.atCursor })
        glass.echo("echo Здравей 🌇")
        #expect(line.shown(in: glass.atCursor) == "echo Здравей 🌇")
        _ = line.sent([0x7F], rows: { nil })
        glass.rows[0].removeLast()
        #expect(line.shown(in: glass.atCursor) == "echo Здравей ")
    }

    @Test func fishChangesTheCase() {
        var line = TypedLine(), glass = Glass(rows: ["ina@web ~> "])
        _ = line.sent(bytes("screen -x"), rows: { glass.atCursor })
        glass.echo("screen -X")
        #expect(line.shown(in: glass.atCursor) == "screen -x")
    }

    @Test func signsInTheOutput() {
        var signs = ScreenSigns()
        #expect(signs.read(bytes("hello")) == [])
        #expect(signs.read(bytes("\u{1B}[!p\u{1B}[?3;4l\u{1B}[4l\u{1B}>\u{1B}[?1049h")) == .began)
        #expect(signs.read(bytes("text\u{1B}[?1049l")) == .ended)
        // Cut in the middle.
        #expect(signs.read(bytes("text\u{1B}[?10")) == [])
        #expect(signs.read(bytes("49h more")) == .began)
        #expect(signs.read(bytes("\u{1B}")) == [])
        #expect(signs.read(bytes("[?1l\u{1B}>")) == .mayHaveEnded)
        #expect(signs.read(bytes("\u{1B}[?25l\u{1B}[1;30r")) == [])
    }
}

@Suite struct Suggesting {
    private let running = [RunningName(name: "work", others: ["12.work", "12"], isAttached: true), RunningName(name: "web", others: ["34.web", "34"], isAttached: false)]

    private func lines(_ typed: String, names: RunningNames = .unknown, saved: [String] = [], past: [String] = []) -> [String] {
        Suggestions.find(for: typed, names: names, saved: saved, past: PastCommands(oldestFirst: past)).map(\.line)
    }

    @Test func theNamesThatAreRunningComeFirst() {
        #expect(lines("screen -x", names: .known(running), past: ["screen -x work", "screen -x old"]) == ["screen -x work", "screen -x web"])
        #expect(lines("screen -x ", names: .known(running)) == ["screen -x work", "screen -x web"])
        #expect(lines("screen -r ", names: .known(running)) == ["screen -r web", "screen -r work"])
        #expect(lines("screen -d -r w", names: .known(running)) == ["screen -d -r work", "screen -d -r web"])
        #expect(lines("screen -dr wo", names: .known(running)) == ["screen -dr work"])
        #expect(lines("tmux a -t", names: .known(running)) == ["tmux a -t work", "tmux a -t web"])
        #expect(lines("tmux attach -d -t we", names: .known(running)) == ["tmux attach -d -t web"])
        // The whole name stands there already.
        #expect(lines("screen -x work", names: .known(running)) == [])
    }

    @Test func aNameIsShownAlone() {
        let found = Suggestions.find(for: "screen -x w", names: .known(running))
        #expect(found.first == Suggestion(line: "screen -x work", rest: "ork", label: "work", typed: 1))
        let bare = Suggestions.find(for: "screen -x", names: .known(running))
        #expect(bare.first == Suggestion(line: "screen -x work", rest: " work", label: "work", typed: 0))
    }

    @Test func whatIsGoneIsNotSuggested() {
        #expect(lines("screen -x ", names: .known([]), saved: ["screen -x saved"], past: ["screen -x old"]) == [])
        #expect(lines("screen -x ", names: .asked, past: ["screen -x old"]) == [])
        // Cannot be asked: then what was typed before is better than nothing.
        #expect(lines("screen -x ", names: .unknown, past: ["screen -x old"]) == ["screen -x old"])
        #expect(lines("screen -x 12", names: .known(running), past: ["screen -x 12.work", "screen -x 99.old"]) == ["screen -x 12.work"])
        // Behind -S the name may be a new one.
        #expect(lines("screen -S w", names: .known(running), past: ["screen -S wiki"]) == ["screen -S work", "screen -S web", "screen -S wiki"])
    }

    @Test func whereANameBelongs() {
        for line in ["screen", "screen ", "screen -ls", "screen -dmS new", "screen -x work -p 0", "screen vim", "tmux", "tmux a", "tmux new -t", "tmuxinator a -t", "ls -x", "screen work"] {
            #expect(NameQuestion(line) == nil, "\(line)")
        }
        for line in ["screen -x", "screen -r ", "screen -D -RR", "screen -S we", "screen -d -r we", "tmux at -t", "tmux kill-session -t w"] {
            #expect(NameQuestion(line) != nil, "\(line)")
        }
    }

    @Test func savedThenHistoryThenCommonOnes() {
        #expect(
            lines("sudo a", saved: ["sudo apt autoremove", "sudo alpha"], past: ["sudo apt full-upgrade"])
                == ["sudo alpha", "sudo apt autoremove", "sudo apt full-upgrade"])
        #expect(lines("sudo apt", past: ["sudo apt full-upgrade"]) == ["sudo apt full-upgrade", "sudo apt update", "sudo apt upgrade"])
        #expect(lines("screen -") == ["screen -ls", "screen -x", "screen -r"])
    }

    @Test func neverMoreThanThreeAndNoneTwice() {
        let past = (1...20).map { "git commit \($0)" } + ["git status", "git status"]
        let found = lines("git ", saved: ["git status"], past: past)
        #expect(found.count == 3 && Set(found).count == 3 && found[0] == "git status")
    }

    @Test func theNewestFirstThenTheMostUsed() {
        let past = ["cd /one", "cd /often", "cd /often", "cd /often", "cd /two", "ls", "cd /new"]
        #expect(lines("cd ", past: past) == ["cd /new", "cd /often", "cd /two"])
    }

    @Test func oneLetterIsNotEnough() {
        #expect(lines("l", past: ["ls"]) == [])
        #expect(lines("", past: ["ls"]) == [])
        #expect(lines("  l", past: ["ls"]) == [])
        #expect(lines("df").first == "df -h")
    }

    @Test func whatStandsThereIsNotSuggested() {
        #expect(!lines("ls -la", past: ["ls -la", "ls -la "]).contains { $0.hasPrefix("ls -la") && $0.count < 8 })
        #expect(lines("uptime ", past: ["uptime"]) == [])
    }

    @Test func theLabelBeginsWithTheWordThatIsTyped() {
        let found = Suggestions.find(for: "sudo apt", past: PastCommands(oldestFirst: ["sudo apt autoremove"]))
        #expect(found.first == Suggestion(line: "sudo apt autoremove", rest: " autoremove", label: "apt autoremove", typed: 3))
        let next = Suggestions.find(for: "sudo apt ", past: PastCommands(oldestFirst: ["sudo apt autoremove"]))
        #expect(next.first == Suggestion(line: "sudo apt autoremove", rest: "autoremove", label: "autoremove", typed: 0))
        // A blank before it hides a command from the history. It stays.
        #expect(Suggestions.find(for: " upti").first == Suggestion(line: " uptime", rest: "me", label: "uptime", typed: 4))
        for one in found + next { #expect(one.line.hasSuffix(one.rest)) }
    }

    @Test func passwordsInTheHistoryStayThere() {
        let secret = [
            "mysql -u root -phunter2", "mysqldump -phunter2 site", "curl -u me:hunter2 https://example.org", "git clone https://me:hunter2@example.org/site.git",
            "export DB_PASSWORD=hunter2", "sshpass -p hunter2 ssh me@example.org", "redis-cli -a hunter2", "echo 'root:hunter2' | chpasswd", "API_TOKEN=hunter2 ./run",
        ]
        #expect(PastCommands(oldestFirst: secret).texts == [])
        for line in ["mysql -u root -p", "git clone https://example.org/me@home.git", "ssh -p 2222 me@example.org", "passwd", "docker run -p 80:80 nginx", "curl -I https://example.org"] {
            #expect(!SecretWords.are(in: line), "\(line)")
        }
    }

    @Test func whatIsTypedHereCountsAtOnce() {
        var past = PastCommands(oldestFirst: ["ping one", "ping one", "ping two"])
        past.add("ping three")
        #expect(past.fitting("ping") == ["ping three", "ping one", "ping two"])
        past.add(" ping hidden")
        past.add("export TOKEN=1")
        #expect(!past.texts.contains { $0.contains("hidden") || $0.contains("TOKEN") })
        // A new connection reads the file again.
        past.replace(oldestFirst: ["ping one", "ping two", "ping four"])
        #expect(past.fitting("ping").first == "ping three" && past.texts.count == 4)
    }

    @Test func nothingDangerousAmongTheCommonOnes() {
        for line in CommonCommands.all {
            #expect(!["rm ", "reboot", "shutdown", "mkfs", "dd ", "kill", "prune", " down"].contains { line.contains($0) }, "\(line)")
        }
        #expect(Set(CommonCommands.all).count == CommonCommands.all.count)
    }

    @Test func aBigHistoryIsFastEnough() {
        let lines = (0..<5000).map { "command-\($0 % 3000) with some words" }
        let past = PastCommands(oldestFirst: lines)
        let clock = ContinuousClock()
        let time = clock.measure { for _ in 0..<20 { _ = Suggestions.find(for: "command-1", past: past) } }
        #expect(time < .seconds(2))
    }
}

@Suite struct RoomForSuggestions {
    @Test func onlyTheLongOnesGiveWay() {
        #expect(ChipRoom.widths([50, 60, 70], room: 400, gap: 7) == [50, 60, 70])
        #expect(ChipRoom.widths([50, 300, 300], room: 364, gap: 7) == [50, 150, 150])
        #expect(ChipRoom.widths([300, 100, 300], room: 314, gap: 7) == [100, 100, 100])
        #expect(ChipRoom.widths([500], room: 300, gap: 7) == [300])
        #expect(ChipRoom.widths([], room: 300, gap: 7) == [])
        for room in stride(from: 40.0, to: 400, by: 13) {
            #expect(ChipRoom.widths([90, 200, 130], room: room, gap: 7).reduce(0, +) + 14 <= room + 0.001)
        }
    }

    @Test func wholeRows() {
        #expect(ChipRoom.rows(cell: 15.8) == 2 && ChipRoom.rows(cell: 14.5) == 2 && ChipRoom.rows(cell: 9) == 4 && ChipRoom.rows(cell: 30) == 1)
        #expect(ChipRoom.rows(cell: 0) == 2)
        // The piece of a row that is left over anyway counts too.
        #expect(ChipRoom.rows(cell: 15.8, rest: 14) == 1 && ChipRoom.rows(cell: 15.8, rest: 7) == 2 && ChipRoom.rows(cell: 32, rest: 31) == 1)
    }

    @Test func theTextMovesOnceAndStays() {
        // At the lower edge: up when the first ones come, and it stays there without them.
        #expect(ChipRoom.lift(now: 0, rows: 2, below: 0, above: 20, hasChips: false) == 0)
        #expect(ChipRoom.lift(now: 0, rows: 2, below: 0, above: 20, hasChips: true) == 2)
        #expect(ChipRoom.lift(now: 2, rows: 2, below: 0, above: 20, hasChips: false) == 2)
        // In the middle there is room.
        #expect(ChipRoom.lift(now: 0, rows: 2, below: 10, above: 10, hasChips: true) == 0)
        #expect(ChipRoom.lift(now: 2, rows: 2, below: 4, above: 16, hasChips: false) == 2)
        #expect(ChipRoom.lift(now: 2, rows: 2, below: 5, above: 15, hasChips: false) == 0)
        // After `clear` the line stands at the top.
        #expect(ChipRoom.lift(now: 2, rows: 2, below: 20, above: 0, hasChips: true) == 0)
        // Bigger letters: other rows.
        #expect(ChipRoom.lift(now: 2, rows: 1, below: 0, above: 9, hasChips: false) == 1)
    }

    @Test func aTapAfterFastTyping() {
        let one = Suggestions.find(for: "upt")[0]
        #expect(one.rest(behind: "upt") == "ime" && one.rest(behind: "upti") == "me")
        #expect(one.rest(behind: "upx") == nil && one.rest(behind: "uptime") == nil)
    }

    @Test func aPasswordTypedByTheAppIsNotFollowed() {
        var line = TypedLine()
        let prompt = RowsAtCursor(line: "root@web:~# ")
        _ = line.sent(Array("ec".utf8), rows: { prompt })
        #expect(line.typed == "ec")
        line.beSilent()
        #expect(line.sent(Array("hunter2".utf8), rows: { prompt }) == nil && line.typed == nil)
        #expect(line.shown(in: RowsAtCursor(line: "root@web:~# hunter2")) == nil && line.sent([0x0D], rows: { prompt }) == nil)
    }
}
