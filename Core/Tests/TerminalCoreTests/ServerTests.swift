import Foundation
import Testing

@testable import TerminalCore

/// Against real OpenSSH servers. `Tests/run.sh` starts them and sets the names; without them these tests are skipped.
enum RealServers {
    static let new = ProcessInfo.processInfo.environment["SSH_NEW"] ?? ""
    static let old = ProcessInfo.processInfo.environment["SSH_OLD"] ?? ""
    static let areThere = !new.isEmpty && !old.isEmpty
}

/// A connection, what it said, and short words for what the tests do all the time.
struct Session {
    static let password = "correct horse"

    let connection: SSHConnection
    let recorder = Recorder()

    init(_ connection: SSHConnection) { self.connection = connection }

    init(
        _ host: String, _ port: Int = 22, user: String = "tester", login credentials: Credentials = .password(password),
        hosts: any KnownHosts = TemporaryKnownHosts(), keepAlive: KeepAlive? = .standard, tmux: String? = nil,
        ask: SSHConnection.Ask? = nil, loginTimeout: Duration = .seconds(30), connectTimeout: Duration = .seconds(12)
    ) {
        var server = Server(host: host, port: port, username: user)
        if let tmux { (server.keepWorkRunning, server.sessionName) = (true, tmux) }
        connection = SSHConnection(
            SSHDriver.Settings(
                server: server, credentials: credentials, knownHosts: hosts, keepAlive: keepAlive, language: .english,
                ask: ask, connectTimeout: connectTimeout, loginTimeout: loginTimeout))
    }

    func start(columns: Int = 80, rows: Int = 24) async {
        await recorder.record(connection)
        await connection.start(size: TerminalSize(columns: columns, rows: rows))
    }

    /// Starts and says yes to the fingerprint, if there is a question. True once the terminal is there.
    @discardableResult
    func open(columns: Int = 80, rows: Int = 24) async -> Bool {
        await start(columns: columns, rows: rows)
        await recorder.wait(30) { !$0.questions.isEmpty || $0.readyCount > 0 || $0.reason != nil }
        if let question = await recorder.questions.first { await connection.answer(question, trust: true) }
        await recorder.wait(30) { $0.readyCount > 0 || $0.reason != nil }
        return await recorder.reason == nil
    }

    /// Runs a command and waits for its end. Returns everything that was printed, without the command itself.
    @discardableResult
    func run(_ command: String, _ seconds: Double = 20) async -> String {
        let sign = "\(UInt32.random(in: 1_000_000_000...UInt32.max))"
        let mark = await recorder.bytes.count
        // Split in two, so that the echo of the command does not look like its end.
        await connection.type("\(command); echo \"end-\"\"\(sign)\"\r")
        let echo = Array("\"\(sign)\"".utf8)
        let end = Array("end-\(sign)".utf8)
        await recorder.wait(seconds) { $0.bytes.firstIndex(of: end, from: mark) != nil || $0.reason != nil }
        let bytes = await recorder.bytes
        let to = bytes.firstIndex(of: end, from: mark) ?? bytes.count
        // The echo can be there twice, if the shell was not ready yet.
        var from = mark
        while let found = bytes.firstIndex(of: echo, from: from), found + echo.count <= to { from = found + echo.count }
        return String(decoding: bytes[from..<to], as: UTF8.self)
    }

    /// The lines that consist of seven digits.
    func numbers() async -> [Int] {
        await recorder.bytes.split(separator: 0x0A).compactMap { line in
            line.count == 7 ? Int(String(decoding: line, as: UTF8.self)) : nil
        }
    }

    func close() async {
        await connection.close()
        _ = await recorder.closed()
    }
}

extension [UInt8] {
    func firstIndex(of other: [UInt8], from start: Int = 0) -> Int? {
        guard let first = other.first, start <= count else { return nil }
        var index = start
        while let found = self[index...].firstIndex(of: first), found + other.count <= count {
            if self[found..<(found + other.count)].elementsEqual(other) { return found }
            index = found + 1
        }
        return nil
    }
}

@Suite(.enabled(if: RealServers.areThere), .timeLimit(.minutes(3))) struct ServerTests {
    static let both = [RealServers.new, RealServers.old]
    let new = RealServers.new

    private static func hex(_ text: String) -> String { text.utf8.map { String(format: "%02x", $0) }.joined() }

    // MARK: Logging in

    @Test(arguments: both) func rightPassword(_ host: String) async {
        let session = Session(host)
        #expect(await session.open())
        #expect(await session.run("whoami").contains("tester"))
        #expect(await session.recorder.events.first == .connecting)
        await session.connection.type("exit 3\r")
        #expect(await session.recorder.closed() == .ended(status: 3))
    }

    @Test(arguments: both) func wrongPassword(_ host: String) async {
        let session = Session(host, login: .password("wrong"))
        await session.open()
        #expect(await session.recorder.closed(20) == .wrongPassword)
        #expect(await session.recorder.readyCount == 0)
    }

    @Test func unknownUser() async {
        let session = Session(new, user: "nobody-here")
        await session.open()
        #expect(await session.recorder.closed(20) == .wrongPassword)
    }

    @Test func cyrillicPassword() async {
        let session = Session(new, user: "ivan", login: .password("Тайна-42 ѝ"))
        #expect(await session.open())
        #expect(await session.run("whoami").contains("ivan"))
        await session.close()
    }

    @Test func passwordThroughQuestions() async {
        let session = Session(new, 2203)
        #expect(await session.open())
        #expect(await session.run("whoami").contains("tester"))
        await session.close()
        let wrong = Session(new, 2203, login: .password("wrong"))
        await wrong.open()
        #expect(await wrong.recorder.closed(20) == .wrongPassword)
    }

    @Test func passwordAndCode() async {
        // The password is answered by itself, the code is asked for.
        let first = Session(new, user: "ivan", login: .password("Тайна-42 ѝ"))
        await first.open()
        await first.run("cp -f ~/codes ~/.google_authenticator")  // every code works only once
        await first.close()
        let asked = Counter()
        let session = Session(new, 2208, user: "ivan", login: .password("Тайна-42 ѝ")) { prompts in
            asked.add()
            guard prompts.count == 1, prompts[0].text.contains("Verification code") else { return nil }
            return ["10000000"]
        }
        #expect(await session.open())
        #expect(asked.value == 1)
        await session.close()

        let nobodyToAsk = Session(new, 2208, user: "ivan", login: .password("Тайна-42 ѝ"))
        await nobodyToAsk.open()
        #expect(await nobodyToAsk.recorder.closed() == .moreStepsNeeded)
    }

    @Test(arguments: both) func ownKey(_ host: String) async throws {
        let key = SSHPrivateKey(comment: "test")
        let stranger = Session(host, login: .key(key))
        await stranger.open()
        #expect(await stranger.recorder.closed(20) == .keyNotAccepted)

        let first = Session(host)
        await first.open()
        await first.run("mkdir -p -m 700 ~/.ssh; echo '\(key.publicLine)' >> ~/.ssh/authorized_keys; chmod 600 ~/.ssh/authorized_keys")
        await first.close()

        // As it comes back from the Keychain.
        let session = Session(host, login: .key(try SSHPrivateKey(openSSH: key.openSSHText)))
        #expect(await session.open())
        #expect(await session.run("whoami").contains("tester"))
        await session.close()

        if host == new {
            let onlyKeys = Session(new, 2204, login: .key(key))
            #expect(await onlyKeys.open())
            await onlyKeys.close()
            let both = Session(new, 2205, login: .key(key, password: Session.password))
            #expect(await both.open())
            await both.close()
            let half = Session(new, 2205, login: .key(key))
            await half.open()
            #expect(await half.recorder.closed() == .moreStepsNeeded)
        }
    }

    @Test func passwordWhereOnlyKeysAreAllowed() async {
        let session = Session(new, 2204)
        await session.open()
        #expect(await session.recorder.closed() == .passwordNotAllowed)
    }

    // MARK: Who is the server?

    @Test func firstVisitThenKnownThenChanged() async throws {
        let hosts = TemporaryKnownHosts()
        let proxy = try await Proxy(host: new)

        let first = Session("127.0.0.1", proxy.port, hosts: hosts)
        await first.start()
        #expect(await first.recorder.wait { !$0.questions.isEmpty })
        let question = try #require(await first.recorder.questions.first)
        #expect(question.kind == .new)
        #expect(question.key.algorithm == "ssh-ed25519")
        // Nothing happens before the answer.
        try await Task.sleep(for: .milliseconds(500))
        #expect(await first.recorder.readyCount == 0)
        await first.connection.answer(question, trust: true)
        #expect(await first.recorder.wait { $0.readyCount == 1 })
        // The server itself shows the same fingerprint.
        let shown = await first.run("ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub")
        #expect(shown.contains(question.key.fingerprint))
        await first.close()

        let second = Session("127.0.0.1", proxy.port, hosts: hosts)
        #expect(await second.open())
        #expect(await second.recorder.questions.isEmpty)
        await second.close()

        // Another machine answers at the same address.
        proxy.change { $0.host = RealServers.old }
        let third = Session("127.0.0.1", proxy.port, hosts: hosts)
        await third.start()
        #expect(await third.recorder.wait { !$0.questions.isEmpty })
        let warning = try #require(await third.recorder.questions.first)
        #expect(warning.kind == .changed(old: question.key))
        #expect(warning.key != question.key)
        await third.connection.answer(warning, trust: false)
        #expect(await third.recorder.closed() == .hostKeyChanged)
        #expect(await third.recorder.readyCount == 0)
        #expect(await hosts.key(host: "127.0.0.1", port: proxy.port) == question.key)

        // The person knows why and accepts it.
        let fourth = Session("127.0.0.1", proxy.port, hosts: hosts)
        #expect(await fourth.open())
        await fourth.close()
        #expect(await hosts.key(host: "127.0.0.1", port: proxy.port) == warning.key)
        await proxy.stop()
    }

    /// Without a yes nothing about the person may leave the phone, not even the name.
    @Test func nothingIsSentBeforeTheAnswer() async throws {
        let admin = Session(new, user: "root")
        #expect(await admin.open())
        let session = Session(new, user: "secret-name-\(UInt16.random(in: 0...9999))")
        await session.start()
        #expect(await session.recorder.wait { !$0.questions.isEmpty })
        try await Task.sleep(for: .milliseconds(300))
        let seen = await admin.run("echo count=$(ps ax -o args | grep '^sshd' | grep -c 'secret-name')=")
        #expect(seen.contains("count=0="))
        await session.connection.answer(try #require(await session.recorder.questions.first), trust: false)
        #expect(await session.recorder.closed() == .hostKeyNotTrusted)
        await admin.close()
    }

    @Test func otherKindOfHostKey() async throws {
        let session = Session(new, 2210)
        await session.start()
        #expect(await session.recorder.wait { !$0.questions.isEmpty })
        #expect(await session.recorder.questions.first?.key.kind == "ECDSA")
        await session.close()
    }

    /// The person thinks longer than the server waits. The yes still counts for the next time.
    @Test func aYesThatComesTooLate() async throws {
        let hosts = TemporaryKnownHosts()
        let proxy = try await Proxy(host: new)
        let session = Session("127.0.0.1", proxy.port, hosts: hosts)
        await session.start()
        #expect(await session.recorder.wait { !$0.questions.isEmpty })
        await proxy.cut()
        #expect(await session.recorder.closed() == .closedByServer(""))
        await session.connection.answer(try #require(await session.recorder.questions.first), trust: true)
        try await Task.sleep(for: .milliseconds(200))
        let next = Session("127.0.0.1", proxy.port, hosts: hosts)
        #expect(await next.open())
        #expect(await next.recorder.questions.isEmpty)
        await next.close()
        await proxy.stop()
    }

    // MARK: The terminal

    @Test(arguments: both) func sizeAndItsChange(_ host: String) async {
        let session = Session(host)
        #expect(await session.open(columns: 91, rows: 33))
        #expect(await session.run("stty size").contains("33 91"))
        await session.connection.resize(TerminalSize(columns: 60, rows: 48))
        #expect(await session.run("stty size").contains("48 60"))
        // A view that is just being laid out.
        await session.connection.resize(TerminalSize(columns: 0, rows: -5))
        #expect(await session.run("stty size").contains("1 2"))
        await session.close()
    }

    /// The keyboard slides in while the connection is being made. The last size counts, whenever it came.
    @Test func resizeWhileConnecting() async throws {
        let proxy = try await Proxy(host: new)
        proxy.change { $0.delay = .milliseconds(40) }
        let session = Session("127.0.0.1", proxy.port)
        await session.start()
        await session.recorder.wait { !$0.questions.isEmpty }
        if let question = await session.recorder.questions.first { await session.connection.answer(question, trust: true) }
        var columns = 50
        while await session.recorder.readyCount == 0, await session.recorder.reason == nil {
            columns += 1
            await session.connection.resize(TerminalSize(columns: columns, rows: 10))
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(await session.run("stty size").contains("10 \(columns)"))
        await session.close()
        await proxy.stop()
    }

    @Test(arguments: both) func cyrillicBothWays(_ host: String) async {
        let session = Session(host)
        #expect(await session.open(columns: 200))
        let text = "Здравей, свят! ѝ ЪЬЮЯ 👋"
        #expect(await session.run("printf '%s' '\(text)' | od -An -tx1 | tr -d ' \\n'").contains(
            Self.hex(text)))
        #expect(await session.run("echo '\(text)'").contains(text))
        #expect(await session.run("echo $LANG $TERM").contains("C.UTF-8 xterm-256color"))
        // The terminal of the server knows that a letter has two bytes: one delete takes one letter.
        // OpenSSH before 7.4 cannot be told.
        guard host == new else { return await session.close() }
        await session.connection.type("cat > /tmp/line-$$\r")
        try? await Task.sleep(for: .milliseconds(300))
        await session.connection.type("аб\u{7F}\r\u{4}")
        #expect(await session.run("od -An -tx1 /tmp/line-$$").contains("d0 b0 0a"))
        await session.close()
    }

    @Test func controlCEndsSleep() async {
        let session = Session(new)
        #expect(await session.open())
        await session.connection.type("sleep 100\r")
        try? await Task.sleep(for: .milliseconds(500))
        let clock = ContinuousClock()
        let start = clock.now
        await session.connection.send(KeyBytes.text("с", .control))
        #expect(await session.run("echo $?").contains("130"))
        #expect(clock.now - start < .seconds(3))
        await session.close()
    }

    @Test(arguments: both) func tenMegabytes(_ host: String) async {
        let session = Session(host)
        #expect(await session.open())
        // Numbered lines: every one has to arrive, once and in order.
        await session.run("stty -onlcr")
        await session.recorder.forget()
        let lines = 1_310_720
        await session.connection.type("echo; seq -f %07.0f 1 \(lines); echo end-of-it\r")
        #expect(await session.recorder.wait(90) { $0.bytes.firstIndex(of: Array("end-of-it".utf8), from: max(0, $0.bytes.count - 200)) != nil && $0.bytes.count > 10_000_000 })
        let numbers = await session.numbers()
        let isComplete = numbers.elementsEqual(1...lines)
        #expect(numbers.count == lines)
        #expect(isComplete)
        await session.close()
    }

    @Test func bannerIsShownWithoutTricks() async {
        let session = Session(new, 2209)
        #expect(await session.open())
        let text = await session.recorder.text
        #expect(text.contains("Добре дошъл!\r\n]0;bad titleSecond line\r\n"))
        await session.close()
    }

    @Test func renewedKeysLoseNothing() async throws {
        let session = Session(new, 2206)
        #expect(await session.open())
        // The server renews the keys every 64 kB, that is about 160 times here, while there is typing and resizing.
        await session.run("stty -onlcr -echo")
        await session.recorder.forget()
        await session.connection.type("cat > /tmp/typed-$$ & echo; seq -f %07.0f 1 1300000; echo end-of-it\r")
        for round in 0..<200 {
            await session.connection.resize(TerminalSize(columns: 80 + round % 7, rows: 24))
            await session.connection.type("x")
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(await session.recorder.wait(90) { $0.bytes.firstIndex(of: Array("end-of-it".utf8), from: max(0, $0.bytes.count - 300)) != nil && $0.bytes.count > 1_000_000 })
        let numbers = await session.numbers()
        let isComplete = numbers.elementsEqual(1...1_300_000)
        #expect(numbers.count == 1_300_000)
        #expect(isComplete)
        // All 200 letters are now waiting in the line of the shell.
        await session.recorder.forget()
        await session.connection.type("\u{1}echo 'typed:\u{5}:'\r")
        #expect(await session.recorder.wait(for: "typed:" + String(repeating: "x", count: 200) + ":"))
        await session.close()
    }

    // MARK: When it breaks

    @Test func aServerThatDisappears() async throws {
        let proxy = try await Proxy(host: new)
        let session = Session("127.0.0.1", proxy.port, keepAlive: KeepAlive(interval: .milliseconds(300), unanswered: 2))
        #expect(await session.open())
        // Quiet, but alive: the keep alive packets are answered.
        try await Task.sleep(for: .seconds(3))
        #expect(await session.recorder.reason == nil)
        #expect(await session.run("echo still here").contains("still here"))
        proxy.change { $0.isSilent = true }
        #expect(await session.recorder.closed(5) == .lost)
        await proxy.stop()
    }

    @Test func checkAfterComingBack() async throws {
        let proxy = try await Proxy(host: new)
        let session = Session("127.0.0.1", proxy.port, keepAlive: nil)
        #expect(await session.open())
        await session.connection.check(within: .milliseconds(700))
        try await Task.sleep(for: .seconds(1))
        #expect(await session.recorder.reason == nil)
        proxy.change { $0.isSilent = true }
        await session.connection.check(within: .milliseconds(700))
        #expect(await session.recorder.closed(3) == .lost)
        await proxy.stop()
    }

    /// Several checks that overlap, on a slow line. None may mistake the beginning of another for silence.
    @Test func checksDoNotDisturbEachOther() async throws {
        let proxy = try await Proxy(host: new)
        let session = Session("127.0.0.1", proxy.port, keepAlive: KeepAlive(interval: .milliseconds(990), unanswered: 1))
        #expect(await session.open())
        proxy.change { $0.delay = .milliseconds(150) }
        for _ in 0..<12 {
            await session.connection.check(within: .milliseconds(1000))
            try await Task.sleep(for: .milliseconds(330))
        }
        #expect(await session.recorder.reason == nil)
        await session.close()
        await proxy.stop()
    }

    /// The length of a packet was damaged. What follows is only noise, and must not pass for a sign of life.
    @Test(arguments: [UInt32(33_000), 900_000, 0, .max]) func aFalseLength(_ length: UInt32) async throws {
        let proxy = try await Proxy(host: new)
        let session = Session("127.0.0.1", proxy.port, keepAlive: KeepAlive(interval: .milliseconds(300), unanswered: 2))
        #expect(await session.open())
        await session.run("true")
        try await Task.sleep(for: .milliseconds(200))
        proxy.change { $0.falseLength = length }
        #expect(await session.recorder.closed(4) == .lost)
        await proxy.stop()
    }

    /// A length that no packet can have is noticed at once, not only by the silence after it.
    @Test(arguments: [UInt32(900_000), 0, .max]) func anImpossibleLength(_ length: UInt32) async throws {
        let proxy = try await Proxy(host: new)
        let session = Session("127.0.0.1", proxy.port, keepAlive: nil)
        #expect(await session.open())
        await session.run("true")
        try await Task.sleep(for: .milliseconds(200))
        proxy.change { $0.falseLength = length }
        await session.connection.type("x")
        #expect(await session.recorder.closed(3) == .lost)
        await proxy.stop()
    }

    @Test func aBrokenConnection() async throws {
        let proxy = try await Proxy(host: new)
        let session = Session("127.0.0.1", proxy.port)
        #expect(await session.open())
        await session.connection.type("sleep 100\r")
        await proxy.cut()
        #expect(await session.recorder.closed(5) == .lost)
        await proxy.stop()
    }

    @Test func aServerThatAsksWhetherWeAreThere() async throws {
        // It hangs up after four seconds without an answer.
        let session = Session(new, 2207, keepAlive: nil)
        #expect(await session.open())
        try await Task.sleep(for: .seconds(8))
        #expect(await session.recorder.reason == nil)
        #expect(await session.run("echo still here").contains("still here"))
        await session.close()
    }

    @Test func theServerIsToldThatWeLeave() async throws {
        let admin = Session(new, user: "root")
        #expect(await admin.open())
        let session = Session(new)
        #expect(await session.open())
        // Its own number, and the port from which we come: `address port address port`.
        let answer = await session.run("echo me=$$ $SSH_CONNECTION=")
        let words = answer.components(separatedBy: "me=").last?.split(separator: " ") ?? []
        let (process, port) = (words.first ?? "?", words.dropFirst(2).first ?? "?")
        #expect(await admin.run("kill -0 \(process) && echo alive").contains("alive"))
        await session.close()
        #expect(await admin.run("until ! kill -0 \(process) 2>/dev/null; do sleep 0.1; done; echo gone").contains("gone"))
        // Said properly, not just hung up.
        #expect(await admin.run("grep 'port \(port):11: disconnected by user' /var/log/ssh.log").contains("Received disconnect"))
        await admin.close()
    }

    @Test func aKilledShell() async {
        let session = Session(new)
        #expect(await session.open())
        await session.connection.type("kill -9 $$\r")
        #expect(await session.recorder.closed() == .ended(status: nil))
    }

    // MARK: The memory of the phone

    /// The screen does not keep up, or somebody is marking text: the server has to wait.
    @Test func aSlowScreenDoesNotFillTheMemory() async throws {
        let session = Session(new)
        let connection = session.connection
        await connection.start(size: TerminalSize(columns: 80, rows: 24))
        var events = connection.events.makeAsyncIterator()
        while let event = await events.next(), event != .ready {
            if case .hostKey(let question) = event { await connection.answer(question, trust: true) }
        }
        await connection.type("yes 'a line that is a little longer than nothing'\r")
        try await Task.sleep(for: .seconds(4))
        // Our own limit, and what the server may send ahead: 2 MB.
        let waiting = connection.queue.waitingBytes
        #expect(waiting > EventQueue.highWater / 2)
        #expect(waiting < 3_000_000, "\(waiting)")
        // The screen is back. Everything goes on, also the way to the server.
        await connection.type("\u{3}")
        await connection.type("echo still-\"\"here\r")
        var last: [UInt8] = []
        let clock = ContinuousClock()
        let start = clock.now
        while last.firstIndex(of: Array("still-here".utf8)) == nil, clock.now - start < .seconds(20) {
            guard case .output(let bytes)? = await events.next() else { break }
            last = last.suffix(100) + bytes
        }
        #expect(last.firstIndex(of: Array("still-here".utf8)) != nil)
        await connection.close()
    }

    /// The last words of a program are not lost, even if they are many and the screen is slow.
    @Test func everythingArrivesBeforeTheEnd() async throws {
        let session = Session(new)
        let connection = session.connection
        await connection.start(size: TerminalSize(columns: 80, rows: 24))
        var bytes: [UInt8] = []
        for await event in connection.events {
            switch event {
            case .hostKey(let question): await connection.answer(question, trust: true)
            case .ready: await connection.type("stty -onlcr; echo; seq -f %07.0f 1 400000; exit 7\r")
            case .output(let new):
                if bytes.count / 500_000 != (bytes.count + new.count) / 500_000 { try await Task.sleep(for: .milliseconds(200)) }
                bytes += new
            case .closed(let reason): #expect(reason == .ended(status: 7))
            case .connecting: break
            }
        }
        let numbers = bytes.split(separator: 0x0A).compactMap { $0.count == 7 ? Int(String(decoding: $0, as: UTF8.self)) : nil }
        let isComplete = numbers.elementsEqual(1...400_000)
        #expect(isComplete)
    }

    /// The app forgets the connection without closing it.
    @Test func nothingStaysBehind() async throws {
        final class Holder: @unchecked Sendable { weak var driver: SSHDriver? }
        let holder = Holder()
        let recorder: Recorder
        do {
            let session = Session(new)
            recorder = session.recorder
            #expect(await session.open())
            let box = session.connection.driver
            try await box.eventLoop.submit { holder.driver = box.value }.get()
            #expect(holder.driver != nil)
        }
        #expect(await recorder.closed(5) == .closed)
        try await Task.sleep(for: .milliseconds(500))
        #expect(holder.driver == nil)
    }

    // MARK: Reasons

    @Test func reasonsBeforeTheLogin() async throws {
        let refused = Session(new, 9)
        await refused.start()
        #expect(await refused.recorder.closed() == .refused)

        let unknown = Session("no-such-host.invalid")
        await unknown.start()
        #expect(await unknown.recorder.closed(20) == .unknownAddress)

        // An address that is only for documentation: nobody has it.
        let silent = Session("198.51.100.7", connectTimeout: .seconds(1))
        await silent.start()
        #expect(await silent.recorder.closed() == .noAnswer)

        for (host, port) in [("", 22), (" ", 22), ("a b", 22), ("x\u{0}y", 22), (new, 0), (new, 70000), (new, -1)] {
            let bad = Session(host, port)
            await bad.start()
            #expect(await bad.recorder.closed() == .unknownAddress, "\(host) \(port)")
        }
    }

    @Test(arguments: [2201, 2202]) func tooOldEncryption(_ port: Int) async {
        let session = Session(new, port)
        await session.start()
        #expect(await session.recorder.closed() == .unsupported)
    }

    @Test func closingAtAnyMoment() async throws {
        for delay in [0, 1, 3, 10, 20, 40, 80, 150, 300] {
            let session = Session(new)
            await session.start()
            try await Task.sleep(for: .milliseconds(delay))
            if let question = await session.recorder.questions.first { await session.connection.answer(question, trust: true) }
            await session.connection.close()
            #expect(await session.recorder.closed(3) == .closed)
            #expect(await session.recorder.events.last == .closed(.closed))
        }
    }

    // MARK: tmux

    @Test(arguments: [("tester", false), ("tester", true), ("fisher", false), ("cshell", false)])
    func workGoesOnAfterABreak(_ user: String, _ isOld: Bool) async throws {
        let host = isOld ? RealServers.old : new
        let name = "work-\(UInt32.random(in: 0...UInt32.max))"
        let hosts = TemporaryKnownHosts()
        let proxy = try await Proxy(host: host)

        let first = Session("127.0.0.1", proxy.port, user: user, hosts: hosts, tmux: name)
        #expect(await first.open(columns: 100, rows: 30))
        #expect(await first.recorder.wait(for: name.prefix(9).description))
        try await Task.sleep(for: .milliseconds(700))
        // Something that only a living shell can know. No `$` or `;` in it, for all kinds of shells.
        await first.connection.type("cd /usr/share\r")
        await first.connection.type("sh -c 'echo $TMUX > /tmp/\(name)'\r")
        try await Task.sleep(for: .milliseconds(500))
        // The phone goes into a tunnel. The server does not notice, for it the old connection still stands.
        proxy.change { $0.isSilent = true }
        await first.connection.type("lost")

        var policy = ReconnectPolicy()
        policy.isReady()
        #expect(policy.decide(after: .lost) == .again(after: .zero))
        proxy.change { $0.isSilent = false }
        let second = Session(first.connection.again())
        // Held the other way round now, and the keyboard is gone.
        #expect(await second.open(columns: 60, rows: 50))
        #expect(await second.recorder.questions.isEmpty)
        try await Task.sleep(for: .milliseconds(700))
        await second.recorder.forget()
        await second.connection.type("pwd\r")
        #expect(await second.recorder.wait(for: "/usr/share"))
        // The old connection, which the server believes to be alive, does not keep the window small.
        await second.connection.type("tmux display -p '#{window_width}x#{window_height}'\r")
        #expect(await second.recorder.wait(for: "60x49"))
        await second.connection.type("exit\r")
        #expect(await second.recorder.closed() == .ended(status: 0))
        await first.connection.close()
        await proxy.stop()
    }

    @Test func tmuxKnowsColoursAndTheFinger() async {
        let session = Session(new, tmux: "colours-\(UInt32.random(in: 0...UInt32.max))")
        #expect(await session.open(columns: 150))
        #expect(await session.recorder.wait(for: "\u{1B}[?1006h"))
        await session.connection.type("tmux display -p '#{client_termfeatures} #{client_utf8} mouse=#{mouse}'\r")
        #expect(await session.recorder.wait { $0.text.contains("RGB") && $0.text.contains("mouse=1") })
        await session.connection.type("exit\r")
        #expect(await session.recorder.closed() == .ended(status: 0))
    }

    @Test func withoutTmuxItSaysHowToGetItAndWorks() async {
        let session = Session(new, user: "plain", tmux: "x")
        #expect(await session.open())
        #expect(await session.recorder.text.contains("sudo apt install tmux"))
        #expect(await session.run("echo works").contains("works"))
        await session.close()
    }

    @Test func tmuxOnAServerThatAllowsOnlyOneChannel() async {
        let session = Session(new, 2211, tmux: "one-\(UInt32.random(in: 0...UInt32.max))")
        #expect(await session.open())
        #expect(await session.recorder.wait(for: "\u{1B}[?1049h"))
        await session.connection.type("exit\r")
        #expect(await session.recorder.closed() == .ended(status: 0))
    }

    @Test func aServerWithoutTerminals() async {
        let session = Session(new, 2212)
        #expect(await session.open())
        await session.connection.type("whoami\nexit\n")
        #expect(await session.recorder.closed() == .ended(status: 0))
        #expect(await session.recorder.text.contains("tester"))
    }

    /// A server without the description of this terminal: `tmux` cannot start, the person gets in all the same.
    @Test func aBrokenTmuxDoesNotLockOut() async {
        let admin = Session(new, user: "root")
        #expect(await admin.open())
        await admin.run("useradd -m -s /bin/bash broken; echo 'broken:correct horse' | chpasswd; mkdir -p ~broken/bin; printf '#!/bin/sh\\n[ \"$1\" = -V ] && echo tmux 3.5 && exit\\necho cannot start; exit 1\\n' > ~broken/bin/tmux; chmod -R a+rx ~broken")
        let session = Session(new, user: "broken", tmux: "x")
        #expect(await session.open())
        #expect(await session.recorder.wait(for: "cannot start"))
        #expect(await session.run("echo works").contains("works"))
        await session.close()
        await admin.close()
    }
}

/// `Tests/run.sh` runs this once more in a container without any network, like a phone in flight mode.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NO_NETWORK"] != nil)) struct FlightModeTests {
    @Test(arguments: ["example.org", "203.0.113.5", "2001:db8::5"]) func saysThatThereIsNoInternet(_ host: String) async {
        let session = Session(host, connectTimeout: .seconds(2))
        await session.start()
        #expect(await session.recorder.closed(20) == .noInternet)
    }
}

/// Servers that are no SSH servers, or bad ones. None of this needs a real one.
@Suite(.timeLimit(.minutes(3))) struct StrangeServerTests {
    private func reason(of words: [UInt8], hangsUp: Bool = true, loginTimeout: Duration = .seconds(1)) async throws -> CloseReason? {
        let parrot = try await Parrot(words, hangsUp: hangsUp)
        let session = Session("127.0.0.1", parrot.port, loginTimeout: loginTimeout)
        await session.start()
        let reason = await session.recorder.closed()
        await parrot.stop()
        return reason
    }

    @Test func otherServices() async throws {
        #expect(try await reason(of: Array("HTTP/1.1 400 Bad Request\r\n\r\n<html>".utf8)) == .notSSH)
        #expect(try await reason(of: Array("220 mail ESMTP\r\n".utf8), hangsUp: false) == .notSSH)
        #expect(try await reason(of: [], hangsUp: false) == .notSSH)
        #expect(try await reason(of: [], hangsUp: true) == .closedByServer(""))
        #expect(try await reason(of: Array("Not allowed at this time\r\n".utf8)) == .closedByServer("Not allowed at this time"))
        #expect(try await reason(of: Array("SSH-1.5-old\r\n".utf8)) == .unsupported)
        #expect(try await reason(of: Array("SSH-2.0-OpenSSH_9.9\r\n".utf8)) == .closedByServer(""))
        #expect(try await reason(of: Array("SSH-2.0-OpenSSH_9.9\r\n".utf8), hangsUp: false) == .noAnswer)
        #expect(try await reason(of: [UInt8](repeating: 0x41, count: 100_000)) == .notSSH)
    }

    /// Reads a message "disconnect" that comes before the encryption.
    @Test func aGoodbyeBeforeTheEncryption() async throws {
        var bytes = Array("SSH-2.0-Test\r\n".utf8)
        let text = Array("Go\u{7} away".utf8)
        let payload: [UInt8] = [1, 0, 0, 0, 2, 0, 0, 0, UInt8(text.count)] + text + [0, 0, 0, 0]
        let padding = 8 - (payload.count + 5) % 8 + 8
        bytes += [0, 0, 0, UInt8(payload.count + padding + 1), UInt8(padding)] + payload + [UInt8](repeating: 0, count: padding)
        #expect(try await reason(of: bytes) == .closedByServer("Go away"))
    }

    @Test func noiseNeverCrashes() async throws {
        await withTaskGroup(of: Void.self) { group in
            for round in 0..<300 {
                group.addTask {
                    var bytes = round % 3 == 0 ? [] : Array("SSH-2.0-x\r\n".utf8)
                    let count = Int.random(in: 0...400)
                    switch round % 5 {
                    case 0: bytes += (0..<count).map { _ in UInt8.random(in: 0...255) }
                    case 1: bytes += [0, 0, 0, UInt8.random(in: 0...60), 4, UInt8.random(in: 0...100)] + (0..<count).map { _ in UInt8.random(in: 0...4) }
                    case 2: bytes += [0xFF, 0xFF, 0xFF, 0xFF] + (0..<count).map { _ in 0xFF }
                    case 3: bytes += [0, 0, 0, 0, 0, 0, 0, 0]
                    default: bytes += [0, 0, 1, 0, 4, 20] + (0..<250).map { _ in UInt8.random(in: 0...2) } + [0, 0, 0, 0]
                    }
                    _ = try? await reason(of: bytes, loginTimeout: .milliseconds(400))
                }
            }
        }
    }

    /// A real server, but the line in between damages what it says, at every possible moment.
    @Test(.enabled(if: RealServers.areThere)) func damagedOnTheWay() async throws {
        let proxy = try await Proxy(host: RealServers.new)
        for after in [0, 5, 40, 200, 800, 1200, 1500, 1700, 1900, 2100, 2300, 2600, 3000, 3500] {
            proxy.change { $0.damageAfter = after }
            let session = Session(
                "127.0.0.1", proxy.port, keepAlive: KeepAlive(interval: .milliseconds(400), unanswered: 2),
                loginTimeout: .seconds(2))
            await session.open()
            await session.connection.type("seq 1 5000\r")
            #expect(await session.recorder.closed(8) != nil, "\(after)")
            await session.close()
        }
        await proxy.stop()
    }
}
