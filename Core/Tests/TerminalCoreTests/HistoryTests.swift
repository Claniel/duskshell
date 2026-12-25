import Testing

@testable import TerminalCore

@Suite struct HistoryTests {
    private func read(_ text: String) -> HistoryAnswer { ShellHistory.read(Array(text.utf8)) }

    @Test func bash() {
        let answer = read("Hello from .bashrc\n=duskshell-history bash\nls\ncd /var/log\nls\n  git status  \n\n")
        #expect(answer == .commands(["git status", "ls", "cd /var/log"]))
    }

    @Test func bashWithTimes() {
        let text = "old one\n#1766600000\nfor i in 1 2\ndo echo $i\ndone\n#1766600001\n# not a time\n#1766600002\necho Здравей\n"
        #expect(
            read("=duskshell-history bash\n" + text)
                == .commands(["echo Здравей", "# not a time", "for i in 1 2\ndo echo $i\ndone", "old one"]))
        // The times were switched off again: many lines after the last one are single commands.
        let many = "#1766600000\n" + (1...60).map { "echo \($0)\n" }.joined()
        guard case .commands(let found) = read("=duskshell-history bash\n" + many) else { Issue.record("nothing"); return }
        #expect(found.count == 60 && found.first == "echo 60")
    }

    @Test func csh() {
        #expect(read("=duskshell-history bash\n#+1766600000\nls\n#+1766600009\nwho\n") == .commands(["who", "ls"]))
    }

    @Test func zsh() {
        // As zsh writes it: the letter у is 0xD1 0x83, and 0x83 becomes 0x83 0xA3.
        var bytes = Array("=duskshell-history zsh\n: 1766600000:0;ls -la\nplain\n: 1766600001:12;echo one \\\ntwo\n: 1766600002:0;echo ".utf8)
        bytes += [0xD1, 0x83, 0xA3, 0xD0, 0xBC]
        bytes += Array("\n: a colon first\n".utf8)
        #expect(ShellHistory.read(bytes) == .commands([": a colon first", "echo ум", "echo one \ntwo", "plain", "ls -la"]))
    }

    @Test func fish() {
        let text = """
            =duskshell-history fish
            - cmd: git status
              when: 1766600000
            - cmd: echo "a\\\\b"\\necho c
              when: 1766600001
              paths:
                - notes.txt
            - cmd: git status
              when: 1766600002

            """
        #expect(read(text) == .commands(["git status", "echo \"a\\b\"\necho c"]))
    }

    @Test func nothingAndNotAllowed() {
        #expect(read("=duskshell-history \n") == .nothing)
        #expect(read("=duskshell-history bash\n\n  \n") == .nothing)
        #expect(read("=duskshell-history denied\n") == .notAllowed)
        #expect(read("This account is only for copying files.\n") == .notAllowed)
        #expect(read("") == .notAllowed)
    }

    @Test func aLongFileIsCutAtALine() {
        let line = "echo 0123456789\n"
        let whole = String(repeating: line, count: ShellHistory.mostBytes / line.utf8.count + 2)
        let cut = "the end of a longer comm" + whole.suffix(ShellHistory.mostBytes - 24)
        guard case .commands(let found) = read("=duskshell-history bash\n" + cut) else { Issue.record("nothing"); return }
        #expect(found == ["echo 0123456789"])
        let many = (1...3000).map { "echo \($0)\n" }.joined()
        guard case .commands(let some) = read("=duskshell-history bash\n" + many) else { Issue.record("nothing"); return }
        #expect(some.count == ShellHistory.mostCommands && some.first == "echo 3000")
    }

    @Test func theQuestionCanBeAskedInAnyShell() {
        let inside = ShellHistory.question.dropFirst("exec sh -c '".count).dropLast()
        #expect(!inside.contains("'") && !inside.contains("!") && !inside.contains("\n"))
    }

    @Test func thePracticeServerHasOne() async {
        let connection = PracticeConnection()
        #expect(await connection.history() == .noAnswer)
        let recorder = Recorder()
        await recorder.record(connection)
        await connection.start(size: TerminalSize(columns: 80, rows: 24))
        await recorder.wait(for: "$ ")
        await connection.type("echo mine\r")
        await recorder.wait(for: "mine\r\n")
        guard case .commands(let found) = await connection.history() else { Issue.record("nothing"); return }
        #expect(found.prefix(4) == ["echo mine", "ping", "cat notes.txt", "ls"])
        #expect(Set(found).count == found.count && found.count > 8)
        await connection.close()
        #expect(await connection.history() == .noAnswer)
    }
}

@Suite(.enabled(if: RealServers.areThere), .timeLimit(.minutes(3))) struct HistoryOnRealServers {
    let new = RealServers.new

    @Test(arguments: ["hist-tmux", "hist-bash"]) func bashFile(_ user: String) async {
        let session = Session(new, user: user, tmux: user == "hist-tmux" ? "history" : nil)
        #expect(await session.open())
        await session.run("printf 'ls\\ncd /tmp\\necho Здравей\\nls\\n' > ~/.bash_history")
        #expect(await session.connection.history() == .commands(["ls", "echo Здравей", "cd /tmp"]))
        // The terminal goes on as if nothing had happened, and one can ask again.
        #expect(await session.run("echo $((40+2))").contains("42"))
        await session.run("chmod 000 ~/.bash_history")
        #expect(await session.connection.history() == .notAllowed)
        await session.run("chmod 600 ~/.bash_history; : > ~/.bash_history")
        #expect(await session.connection.history() == .nothing)
        await session.close()
        #expect(await session.connection.history() == .noAnswer)
    }

    /// Their own shell comes first, whatever else lies around.
    @Test func fishAndCsh() async {
        let fish = Session(new, user: "hist-fish")
        #expect(await fish.open())
        // Fish waits for answers of a terminal at first.
        await fish.connection.type(
            "mkdir -p ~/.local/share/fish; printf '%s\\n' '- cmd: git log' '  when: 1' '- cmd: ls' '  when: 2' > ~/.local/share/fish/fish_history; echo old > ~/.bash_history; echo do\"\"ne\r")
        await fish.recorder.wait(20, for: "done")
        // Fish writes down at once, so the line from above can be the newest one.
        guard case .commands(let found) = await fish.connection.history() else { Issue.record("nothing"); return }
        #expect(found.suffix(2) == ["ls", "git log"], "\(found)")
        await fish.close()

        let csh = Session(new, user: "hist-csh")
        #expect(await csh.open())
        await csh.connection.type("printf '#+1766600000\\nwho\\n#+1766600001\\nw\\n' > ~/.history; echo do\"\"ne\r")
        await csh.recorder.wait(20, for: "done")
        #expect(await csh.connection.history() == .commands(["w", "who"]))
        await csh.close()
    }

    @Test func aServerThatAllowsOnlyOneChannel() async {
        let session = Session(new, 2211, user: "hist-one")
        #expect(await session.open())
        #expect(await session.connection.history() == .notAllowed)
        #expect(await session.run("echo $((40+2))").contains("42"))
        await session.close()
    }

    /// The keys are renewed every 64 KB there, and the file is longer than that.
    @Test func whileTheKeysAreBeingRenewed() async {
        let session = Session(new, 2206, user: "hist-keys")
        #expect(await session.open())
        await session.run("seq -f 'echo number-%g' 9000 > ~/.bash_history")
        await session.connection.type("seq 20000\r")
        for _ in 0..<3 {
            guard case .commands(let found) = await session.connection.history() else { Issue.record("nothing"); return }
            #expect(found.first == "echo number-9000", "\(found.first ?? ""), \(found.count) of them")
            #expect(found.count == ShellHistory.mostCommands)
        }
        await session.close()
    }

    @Test func anOldServer() async {
        let session = Session(RealServers.old, user: "hist-old")
        #expect(await session.open())
        await session.run("printf 'uptime\\n' > ~/.bash_history")
        #expect(await session.connection.history() == .commands(["uptime"]))
        await session.close()
    }
}
