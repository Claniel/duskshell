import Foundation
import Testing

@testable import TerminalCore

private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

/// What the server says about its processes, read without a server.
@Suite struct SurroundingsTests {
    /// The device numbers of /dev/pts/3, 7 and 300.
    private let three = 34819, seven = 34823, threeHundred = 34816 + 44 + (256 << 12)

    private func read(_ me: Int, _ lines: String...) -> Surroundings {
        Surroundings.read(bytes("Hello from .bashrc\n=duskshell-place 100 \(me)\n" + lines.joined(separator: "\n") + "\n"))
    }

    @Test func aShellAlone() {
        #expect(read(0, "101 100 101 \(three) 101 - bash ") == .nothingShared)
        #expect(read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 - vim ") == .nothingShared)
        // Somebody else is in a screen.
        #expect(read(0, "101 100 101 \(three) 101 - bash ", "201 200 201 \(seven) 201 0 screen screen -x work ") == .nothingShared)
    }

    @Test func inAScreen() {
        guard case .screen(let place) = read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 0 screen screen -x work ") else { Issue.record("not found"); return }
        #expect(place == SharedScreen(client: 150, terminal: "pts/3", user: nil, words: ["-x", "work"], canBeTold: true))
        guard case .screen(let far) = read(0, "101 100 101 \(threeHundred) 150 - bash ", "150 101 150 \(threeHundred) 150 0 screen /usr/bin/screen -r ") else { Issue.record("not found"); return }
        #expect(far.terminal == "pts/300" && far.words == ["-r"])
    }

    @Test func aScreenThatWasPutAside() {
        // Ctrl+A Z: it still lives, but the shell is in front.
        #expect(read(0, "101 100 101 \(three) 101 - bash ", "150 101 150 \(three) 101 0 screen screen -x ") == .nothingShared)
    }

    @Test func behindSudoWithATerminalOfItsOwn() {
        let lines = ["101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 - sudo ", "151 150 151 \(seven) 152 - sudo ", "152 151 152 \(seven) 152 0 screen screen -x "]
        guard case .screen(let mine) = Surroundings.read(bytes("=duskshell-place 100 0\n" + lines.joined(separator: "\n"))) else { Issue.record("not found"); return }
        #expect(mine.terminal == "pts/7" && mine.canBeTold && mine.user == nil)
        // Without being root it is seen, but it does not listen.
        guard case .screen(let other) = Surroundings.read(bytes("=duskshell-place 100 1000\n" + lines.joined(separator: "\n"))) else { Issue.record("not found"); return }
        #expect(!other.canBeTold)
    }

    @Test func rootMaySpeakForOthers() {
        guard case .screen(let place) = read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 1000 screen screen -x ") else { Issue.record("not found"); return }
        #expect(place.canBeTold && place.user == 1000)
        #expect(place.fitCommand.hasPrefix("exec sh -c 'exec su -s /bin/sh \"$(id -nu \"$0\")\" -c \"$1\"' 1000 '"))
    }

    @Test func aNeighbourWithALongerName() {
        // pts/3 would also mean pts/300.
        guard case .screen(let place) = read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 0 screen screen -x ", "201 200 201 \(threeHundred) 201 0 screen screen -x ")
        else { Issue.record("not found"); return }
        #expect(place.hasNeighbour && place.canBeTold)
        // Somebody else's cannot be in a session of ours.
        guard case .screen(let other) = read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 0 screen screen -x ", "201 200 201 \(threeHundred) 201 1000 screen screen -x ")
        else { Issue.record("not found"); return }
        #expect(!other.hasNeighbour)
    }

    @Test func tmuxAndWhatCannotBeSeen() {
        #expect(read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 - tmux: client ") == .tmux)
        #expect(read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 - ssh ") == .hidden)
        #expect(read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 \(three) 150 - docker ") == .hidden)
    }

    @Test func aScreenInsideOfTmux() {
        let lines = [
            "101 100 101 \(three) 150 - sh ", "150 101 150 \(three) 150 - tmux: client ", "301 300 301 \(seven) 350 - bash ",
            "350 301 350 \(seven) 350 0 screen screen -x work ",
        ]
        let output = bytes("=duskshell-place 100 0\n" + lines.joined(separator: "\n"))
        #expect(Surroundings.read(output) == .tmux && Surroundings.tmuxTerminal(output) == "pts/3")
        let pane = TmuxPane.read(bytes("=duskshell-pane\n/dev/pts/9 /dev/pts/10\n/dev/pts/3 /dev/pts/7\n"), client: "pts/3")
        #expect(pane == "pts/7")
        guard case .screen(let place) = Surroundings.read(output, pane: pane) else { Issue.record("not found"); return }
        #expect(place.terminal == "pts/7" && place.client == 350 && place.canBeTold)
        #expect(Surroundings.read(output, pane: "pts/3") == .tmux)
        #expect(TmuxPane.read(bytes("=duskshell-pane\n"), client: "pts/3") == nil)
    }

    @Test func onAMac() {
        let text = """
            =duskshell-place 700 501
            701 700 701 ttys003 705 501 -bash
            705 701 705 ttys003 705 501 screen screen -x work
            800 1 800 ?? 0 501 screen SCREEN -S work
            """
        guard case .screen(let place) = Surroundings.read(bytes(text)) else { Issue.record("not found"); return }
        #expect(place == SharedScreen(client: 705, terminal: "ttys003", user: nil, words: ["-x", "work"], canBeTold: true))
    }

    @Test func nonsense() {
        #expect(Surroundings.read([]) == .unknown)
        #expect(Surroundings.read(bytes("This account is only for copying files.\n")) == .unknown)
        #expect(Surroundings.read(bytes("=duskshell-place 100 0\n")) == .unknown)
        #expect(Surroundings.read(bytes("=duskshell-place\n1 2 3\n")) == .unknown)
        #expect(read(0, "101 100 101 \(three) 150 - bash ", "150 101 150 -5 150 0 screen screen ", "x y z") == .nothingShared)
        // A name of a terminal goes into a command, so it may only have letters, digits and slashes.
        #expect(read(0, "101 100 101 pts/3\";reboot;\" 101 0 screen screen ") == .unknown)
    }

    @Test func whatTheFitSays() {
        let place = SharedScreen(client: 150, terminal: "pts/3", user: nil, words: ["-x", "we"], canBeTold: true)
        func session(_ text: String) -> FitAnswer { place.read(bytes(text)) }
        var known = place
        known.session = 12
        #expect(session("=duskshell-fit told 12.work\n12.work\n34.web\n") == .fits(known))
        #expect(session("=duskshell-fit told \n12.only\n") == .fits(known))
        known.session = 34
        #expect(session("=duskshell-fit told \n12.work\n34.web\n") == .fits(known))
        #expect(session("=duskshell-fit told \n12.web1\n34.web2\n") == .fits(place))
        #expect(session("=duskshell-fit told \n") == .cannot)
        #expect(session("=duskshell-fit left\n") == .left)
        #expect(session("=duskshell-fit none\n") == .cannot)
        #expect(session("=duskshell-fit crowded\n") == .cannot)
        #expect(session("") == .cannot)
        #expect(place.giveBackCommand == nil && known.giveBackCommand != nil)
    }

    @Test func theCommandsCanBeGivenToAnyShell() {
        var place = SharedScreen(client: 150, terminal: "pts/3", user: nil, words: [], canBeTold: true)
        place.session = 12
        for command in [Surroundings.question, place.fitCommand, place.giveBackCommand ?? "", SessionProgram.screen.question, SessionProgram.tmux.question,
            AuthorizedKeys.command(adding: "ssh-ed25519 AAAA phone") ?? ""]
        {
            #expect(command.hasPrefix("exec sh -c '") && command.hasSuffix("'"))
            let inside = command.dropFirst("exec sh -c '".count).dropLast()
            #expect(!inside.contains("'") && !inside.contains("!") && !inside.contains("\n"), "\(command)")
        }
    }
}

@Suite struct RunningSessionsTests {
    private func read(_ program: SessionProgram, _ text: String) -> [RunningSession]? { program.read(bytes("Hello\n=duskshell-sessions\n" + text)) }

    @Test func screens() {
        let text = """
            There are screens on:
            \t9268.other\t(12/26/26 18:19:20)\t(Detached)
            \t9266.work\t(12/26/26 18:19:20)\t(Attached)
            \t9270.pts-0.web\t(Multi, attached)
            \t9271.old\t(Dead ???)
            \t9272.a b\t(Detached)
            \t9273.x;reboot\t(Detached)
            6 Sockets in /run/screen/S-root.

            """
        #expect(
            read(.screen, text) == [
                RunningSession(name: "other", others: ["9268.other", "9268"], isAttached: false),
                RunningSession(name: "work", others: ["9266.work", "9266"], isAttached: true),
                RunningSession(name: "pts-0.web", others: ["9270.pts-0.web", "9270"], isAttached: true),
                RunningSession(name: "a", others: ["9272.a", "9272"], isAttached: false),
            ])
    }

    @Test func twoWithTheSameName() {
        let text = "There are screens on:\n\t12.work\t(Attached)\n\t13.work\t(Detached)\n2 Sockets in /tmp/screens/S-me.\n"
        #expect(read(.screen, text)?.map(\.name) == ["12.work", "13.work"])
    }

    @Test func noneAndNothing() {
        #expect(read(.screen, "No Sockets found in /run/screen/S-root.\n\n") == [])
        #expect(read(.screen, "") == [])
        #expect(SessionProgram.screen.read(bytes("no commands here\n")) == nil)
        #expect(read(.tmux, "") == [])
    }

    @Test func tmux() {
        let text = "phone: 1 windows (created Sat Dec 26 18:19:20 2026)\nwork: 2 windows (created Sat Dec 26 18:19:20 2026) [80x24] (attached)\nmy site: 1 windows (created now)\n"
        #expect(read(.tmux, text) == [RunningSession(name: "phone", isAttached: false), RunningSession(name: "work", isAttached: true)])
    }
}

/// With real people of different sizes in one real `screen`.
@Suite(.enabled(if: RealServers.areThere), .timeLimit(.minutes(3))) struct SharedScreenTests {
    let new = RealServers.new

    /// A session with one window, and somebody who only looks how big it is.
    private struct Room {
        let eye: Session
        let name: String

        init(_ host: String, _ user: String, _ name: String, screen: String = "screen") async throws {
            eye = Session(host, user: user)
            // The servers may be left from the last run.
            let name = "\(name)\(Int.random(in: 1000...9999))"
            self.name = name
            try #require(await eye.open(columns: 100, rows: 30))
            await eye.run("\(screen) -dmS \(name) sh -c \"tty > ~/tty-\(name); exec bash --norc\"")
            _ = await size()
        }

        func size() async -> String {
            let text = await eye.run("sh -c \"sleep 0.3; stty size < \\$(cat ~/tty-\(name))\"")
            return text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.last { $0.allSatisfy { $0.isNumber || $0 == " " } && !$0.isEmpty } ?? "?"
        }

        func end() async {
            await eye.run("screen -S \(name) -X quit")
            await eye.close()
        }
    }

    private func join(_ host: String, _ user: String, _ command: String, _ columns: Int, _ rows: Int) async throws -> Session {
        let session = Session(host, user: user)
        try #require(await session.open(columns: columns, rows: rows))
        // Let the shell come up first.
        await session.run("true")
        await session.connection.type(command + "\r")
        #expect(await session.recorder.wait(15) { $0.text.contains("\u{1B}[!p") }, "screen did not begin")
        try await Task.sleep(for: .milliseconds(400))
        return session
    }

    private func place(_ session: Session) async throws -> SharedScreen {
        let answer = await session.connection.surroundings()
        guard case .screen(let place) = answer else {
            Issue.record("not in a screen: \(answer)")
            throw CancellationError()
        }
        return place
    }

    private func fits(_ session: Session) async throws -> SharedScreen {
        let answer = await session.connection.fit(try await place(session))
        guard case .fits(let place) = answer else {
            let names = await session.connection.sessions(of: .screen)
            Issue.record("does not fit: \(answer), \(try await place(session)), \(String(describing: names))")
            throw CancellationError()
        }
        return place
    }

    @Test(arguments: [("new", "screen-one"), ("new", "screen-two"), ("old", "screen-old")])
    func aPhoneAmongTwoComputers(_ which: String, _ user: String) async throws {
        let host = which == "new" ? new : RealServers.old
        let room = try await Room(host, user, "work")
        let first = try await join(host, user, "screen -x \(room.name)", 200, 50)
        #expect(await first.connection.surroundings() != .nothingShared)
        #expect(await room.size() == "50 200")
        let phone = try await join(host, user, "screen -x \(room.name)", 48, 30)
        #expect(await room.size() == "50 200")
        // The one who comes last is what `screen -X fit` would mean.
        let second = try await join(host, user, "screen -x \(room.name)", 120, 40)

        let before = await phone.recorder.bytes.count
        var here = try await fits(phone)
        #expect(await room.size() == "30 48")
        #expect(here.session != nil)
        // No words of `screen` in our last row.
        let shown = await phone.recorder.bytes
        #expect(!String(decoding: shown[before...], as: UTF8.self).contains("command"))
        #expect(await phone.run("echo here").contains("here"))

        // The keyboard comes up.
        await phone.connection.resize(TerminalSize(columns: 48, rows: 18))
        #expect(await room.size() == "30 48")
        here = try await fits(phone)
        #expect(await room.size() == "18 48")

        // Ctrl+A D: we are out, and the others get their size back.
        await phone.connection.type("\u{1}d")
        await phone.recorder.wait(10) { $0.text.contains("detached") }
        #expect(await phone.connection.surroundings() == .nothingShared)
        #expect(await phone.connection.fit(here) == .left)
        #expect(await room.size() == "18 48")
        await phone.connection.giveSizeBack(here)
        #expect(await room.size() == "40 120")
        #expect(await phone.run("whoami").contains(user))

        for session in [phone, first, second] { await session.close() }
        await room.end()
    }

    @Test func theSizeComesBackWhenTheAppGoesAway() async throws {
        let room = try await Room(new, "screen-one", "away")
        let computer = try await join(new, "screen-one", "screen -x \(room.name)", 200, 50)
        let phone = try await join(new, "screen-one", "screen -x \(room.name)", 48, 20)
        let here = try await fits(phone)
        #expect(await room.size() == "20 48")
        // Asked first and closed then, as the app does it: the server waits until we are gone.
        await phone.connection.giveSizeBack(here)
        #expect(await room.size() == "20 48")
        await phone.close()
        try await Task.sleep(for: .seconds(2))
        #expect(await room.size() == "50 200")
        await computer.close()
        await room.end()
    }

    /// With "Keep my work running" the shell is in tmux, and somebody goes into the screen from there.
    @Test func aScreenInsideOfOurTmux() async throws {
        let room = try await Room(new, "tester", "inner")
        let computer = try await join(new, "tester", "screen -x \(room.name)", 150, 45)
        let phone = Session(new, tmux: "around-\(Int.random(in: 1000...9999))")
        try #require(await phone.open(columns: 48, rows: 24))
        try await Task.sleep(for: .seconds(1))
        #expect(await phone.connection.surroundings() == .tmux)
        await phone.connection.type("screen -x \(room.name)\r")
        try await Task.sleep(for: .seconds(1))
        let here = try await fits(phone)
        // tmux has a line of its own.
        #expect(await room.size() == "23 48")
        await phone.connection.type("\u{1}d")
        try await Task.sleep(for: .seconds(1))
        #expect(await phone.connection.surroundings() == .tmux)
        await phone.connection.giveSizeBack(here)
        #expect(await room.size() == "45 150")
        await phone.connection.type("exit\r")
        await phone.close()
        await computer.close()
        await room.end()
    }

    @Test func aloneNothingChanges() async throws {
        let room = try await Room(new, "screen-one", "alone")
        let phone = try await join(new, "screen-one", "screen -r \(room.name)", 48, 20)
        let here = try await fits(phone)
        #expect(await room.size() == "20 48")
        await phone.connection.type("\u{1}d")
        await phone.recorder.wait(10) { $0.text.contains("detached") }
        await phone.connection.giveSizeBack(here)
        #expect(await room.size() == "20 48")
        await phone.close()
        await room.end()
    }

    /// Two sessions, and nobody may look at what `screen` has open: all are told, only ours listens.
    @Test func aScreenThatDoesNotShowItsFiles() async throws {
        let program = "~/bin/screen"
        let (ours, other) = (try await Room(new, "screen-shut", "ours", screen: program), try await Room(new, "screen-shut", "other", screen: program))
        let computer = try await join(new, "screen-shut", "\(program) -x \(ours.name)", 150, 45)
        let stranger = try await join(new, "screen-shut", "\(program) -x \(other.name)", 100, 25)
        let phone = try await join(new, "screen-shut", "\(program) -x \(ours.name)", 48, 20)
        let here = try await fits(phone)
        #expect(await ours.size() == "20 48")
        #expect(await other.size() == "25 100")
        #expect(here.session != nil)
        for session in [phone, computer, stranger] { await session.close() }
        await ours.end()
        await other.end()
    }

    /// Logged in as root, and then somebody else in a terminal of its own.
    @Test func rootInTheScreenOfSomebodyElse() async throws {
        let room = try await Room(new, "screen-root", "game")
        let computer = try await join(new, "screen-root", "screen -x \(room.name)", 150, 45)
        let phone = try await join(new, "root", "su -P - screen-root -c \"screen -x \(room.name)\"", 48, 20)
        let here = try await fits(phone)
        #expect(here.user != nil)
        #expect(await room.size() == "20 48")
        await phone.connection.type("\u{1}d")
        await phone.recorder.wait(10) { $0.text.contains("detached") }
        await phone.connection.giveSizeBack(here)
        #expect(await room.size() == "45 150")
        await phone.close()
        await computer.close()
        await room.end()
    }

    @Test func whatElseHasTheTerminal() async {
        let session = Session(new, user: "tester")
        #expect(await session.open())
        await session.run("true")
        #expect(await session.connection.surroundings() == .nothingShared)
        await session.connection.type("less /etc/passwd\r")
        await session.recorder.wait(for: "root:x")
        #expect(await session.connection.surroundings() == .nothingShared)
        await session.connection.type("q")
        await session.run("true")
        await session.connection.type("tmux new -s look\r")
        var found = Surroundings.unknown
        for _ in 0..<20 where found != .tmux {
            try? await Task.sleep(for: .milliseconds(300))
            found = await session.connection.surroundings()
        }
        #expect(found == .tmux)
        await session.connection.type("exit\r")
        await session.close()

        let kept = Session(new, tmux: "kept")
        #expect(await kept.open())
        #expect(await kept.connection.surroundings() == .tmux)
        await kept.close()
    }

    @Test(arguments: ["plain", "fisher", "cshell"]) func theQuestionWorksInEveryShell(_ user: String) async {
        let session = Session(new, user: user)
        #expect(await session.open())
        #expect(await session.connection.surroundings() == .nothingShared)
        #expect(await session.connection.sessions(of: .screen) == [])
        await session.close()
    }

    @Test func aServerWithOneChannelDoesNotAnswer() async {
        let session = Session(new, 2211)
        #expect(await session.open())
        #expect(await session.connection.surroundings() == .unknown)
        #expect(await session.connection.sessions(of: .screen) == nil)
        #expect(await session.connection.typedBefore() == nil)
        #expect(await session.run("whoami").contains("tester"))
        await session.close()
    }

    @Test func theNamesThatAreRunning() async throws {
        let session = Session(new, user: "screen-auto")
        try #require(await session.open())
        await session.run("screen -dmS web; screen -dmS games")
        let found = await session.connection.sessions(of: .screen) ?? []
        #expect(Set(found.map(\.name)) == ["web", "games"] && found.allSatisfy { !$0.isAttached && $0.others.count == 2 })
        await session.run("screen -S web -X quit; screen -S games -X quit")
        #expect(await session.connection.sessions(of: .screen) == [])
        await session.close()

        let other = Session(new, tmux: "names")
        #expect(await other.open())
        #expect(await other.connection.sessions(of: .tmux)?.contains(RunningSession(name: "names", isAttached: true)) == true)
        await other.close()
    }
}

/// What is said about the connection, and a key instead of the password.
@Suite(.enabled(if: RealServers.areThere), .timeLimit(.minutes(3))) struct ProtectionTests {
    let new = RealServers.new

    @Test func whatBothSidesHaveAgreedOn() async {
        let usual = Session(new)
        #expect(await usual.connection.facts() == nil)
        #expect(await usual.open())
        let facts = await usual.connection.facts()
        // The library asks for this one first.
        #expect(facts?.keyExchange == "ecdh-sha2-nistp384" && facts?.keyExchangeName == "NIST P-384")
        #expect(facts?.cipher == "aes256-gcm@openssh.com" && facts?.cipherName == "AES-256-GCM")
        #expect(facts?.usesKey == false && facts?.hostKey.kind == "Ed25519")
        #expect(await usual.run("ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub").contains(facts?.hostKey.fingerprint ?? "?"))
        await usual.close()

        // A server that lets nothing else through than another way and a smaller cipher.
        let other = Session(new, 2213)
        #expect(await other.open())
        #expect(await other.connection.facts()?.keyExchangeName == "NIST P-256")
        #expect(await other.connection.facts()?.cipherName == "AES-128-GCM")
        await other.close()

        // New keys every 64 kB.
        let renewing = Session(new, 2206)
        #expect(await renewing.open())
        await renewing.run("seq 1000000 1040000")
        #expect(await renewing.connection.facts() == facts)
        await renewing.close()

        let old = Session(RealServers.old)
        #expect(await old.open())
        #expect(await old.connection.facts()?.cipherName == "AES-256-GCM")
        await old.close()

        let modern = Session(new, 2214)
        #expect(await modern.open())
        #expect(await modern.connection.facts()?.keyExchangeName == "Curve25519")
        await modern.close()
    }

    private func file(_ session: Session) async -> [String] {
        await session.run("cat ~/.ssh/authorized_keys").split(whereSeparator: \.isNewline).map(String.init).filter { $0.hasPrefix("ssh-") || $0.hasPrefix("#") }
    }

    private func isIn(_ key: SSHPrivateKey, _ user: String, _ hosts: any KnownHosts) async -> CloseReason? {
        await SSHConnection.problem(with: key, at: Server(host: new, port: 22, username: user), knownHosts: hosts)
    }

    @Test(arguments: ["key-none", "key-fish", "key-csh"]) func aKeyForSomebodyWhoHasNone(_ user: String) async {
        let hosts = TemporaryKnownHosts(), key = SSHPrivateKey(comment: "phone")
        let session = Session(new, user: user, hosts: hosts)
        #expect(await session.open())
        await session.run("rm -rf ~/.ssh")
        #expect(await isIn(key, user, hosts) == .keyNotAccepted)
        #expect(await session.connection.authorize(key) == .ready)
        // Once more: no second line.
        #expect(await session.connection.authorize(key) == .ready)
        #expect(await file(session) == [key.publicLine])
        let rights = await session.run("stat -c %a ~/.ssh ~/.ssh/authorized_keys")
        #expect(rights.contains("700") && rights.contains("600"), "\(rights)")
        #expect(await isIn(key, user, hosts) == nil)
        await session.close()
        // And really in, with a terminal.
        let again = Session(new, user: user, login: .key(key), hosts: hosts)
        #expect(await again.open())
        #expect(await again.connection.facts()?.usesKey == true)
        await again.close()
    }

    @Test func theOtherKeysStay() async {
        let hosts = TemporaryKnownHosts(), key = SSHPrivateKey(comment: "phone"), second = SSHPrivateKey(comment: "phone")
        let session = Session(new, user: "key-some", hosts: hosts)
        #expect(await session.open())
        let before = ["# keys of the office", "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOldKeyOfSomebodyElse00000000000000000000000 office"]
        await session.run("umask 077; mkdir -p ~/.ssh; printf \"\(before[0])\\n\(before[1])\" > ~/.ssh/authorized_keys")
        #expect(await file(session) == before)
        #expect(await session.connection.authorize(key) == .ready)
        #expect(await session.connection.authorize(second) == .ready)
        // The last line had no end, and still nothing was glued together.
        #expect(await file(session) == before + [key.publicLine, second.publicLine])
        #expect(await isIn(key, "key-some", hosts) == nil)
        #expect(await isIn(second, "key-some", hosts) == nil)
        // Switched off by hand with a # it does not count, so it is added once more.
        await session.run("sed -i 's/^ssh-ed25519/#ssh-ed25519/' ~/.ssh/authorized_keys")
        #expect(await isIn(key, "key-some", hosts) == .keyNotAccepted)
        #expect(await session.connection.authorize(key) == .ready)
        #expect(await file(session).filter { !$0.hasPrefix("#") } == [key.publicLine])
        await session.close()
    }

    @Test func whenItCannotWork() async {
        let hosts = TemporaryKnownHosts(), key = SSHPrivateKey(comment: "phone")
        let shut = Session(new, user: "key-shut", hosts: hosts)
        #expect(await shut.open())
        #expect(await shut.connection.authorize(key) == .failed)
        await shut.close()

        // The key stands there, but sshd does not trust a home that everybody may write. Only the login shows that.
        let open = Session(new, user: "key-open", hosts: hosts)
        #expect(await open.open())
        #expect(await open.connection.authorize(key) == .ready)
        #expect(await isIn(key, "key-open", hosts) == .keyNotAccepted)
        await open.close()

        // Not the server that we know.
        #expect(await isIn(key, "key-open", TemporaryKnownHosts()) == .hostKeyNotTrusted)
    }

    @Test func onlyRealKeysGoIntoTheFile() {
        #expect(AuthorizedKeys.command(adding: "ssh-ed25519 AAAA\"; reboot; \" phone") == nil)
        #expect(AuthorizedKeys.command(adding: "ssh-ed25519 AAAA my'phone") == nil)
        #expect(AuthorizedKeys.command(adding: "ssh-ed25519") == nil)
        #expect(AuthorizedKeys.command(adding: "ssh-ed25519 AAAA\nssh-ed25519 BBBB") == nil)
        #expect(AuthorizedKeys.command(adding: SSHPrivateKey(comment: "phone").publicLine) != nil)
    }
}
