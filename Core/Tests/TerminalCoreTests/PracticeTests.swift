import Testing

@testable import TerminalCore

/// Collects what a connection says, so that a test can wait for a text.
actor Recorder {
    private(set) var events: [ConnectionEvent] = []
    private(set) var bytes: [UInt8] = []
    private(set) var reason: CloseReason?
    private(set) var questions: [HostKeyQuestion] = []
    private(set) var readyCount = 0
    private var reader: Task<Void, Never>?

    func record(_ connection: any TerminalConnection) {
        let events = connection.events
        reader = Task { [weak self] in
            for await event in events { await self?.add(event) }
        }
    }

    private func add(_ event: ConnectionEvent) {
        switch event {
        case .output(let new): bytes += new
        case .closed(let why): reason = why
        case .hostKey(let question): questions.append(question)
        case .ready: readyCount += 1
        case .connecting: break
        }
        if case .output = event { return }
        events.append(event)
    }

    var text: String { String(decoding: bytes, as: UTF8.self) }

    func forget() { bytes = [] }

    /// Waits until something is true, at most `seconds`.
    @discardableResult
    func wait(_ seconds: Double = 10, until condition: @Sendable (isolated Recorder) -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let end = clock.now + .milliseconds(Int(seconds * 1000))
        while !condition(self) {
            if clock.now > end { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }

    @discardableResult
    func wait(_ seconds: Double = 10, for text: String) async -> Bool {
        await wait(seconds) { $0.text.contains(text) }
    }

    func closed(_ seconds: Double = 10) async -> CloseReason? {
        await wait(seconds) { $0.reason != nil }
        return reason
    }
}

extension TerminalConnection {
    func type(_ text: String) async { await send(Array(text.utf8)) }
}

@Suite struct PracticeTests {
    let connection = PracticeConnection(language: .english)
    let recorder = Recorder()

    private func begin(columns: Int = 80, rows: Int = 24) async {
        await recorder.record(connection)
        await connection.start(size: TerminalSize(columns: columns, rows: rows))
        await recorder.wait(for: "$ ")
        await recorder.forget()
    }

    @Test func greetsAndSaysThatItIsPractice() async {
        await recorder.record(connection)
        await connection.start(size: TerminalSize(columns: 80, rows: 24))
        #expect(await recorder.wait(for: "This is a practice server."))
        #expect(await recorder.events == [.connecting, .ready])
    }

    @Test func echoesAndRuns() async {
        await begin()
        await connection.type("echo hello\r")
        #expect(await recorder.wait(for: "echo hello\r\nhello\r\n"))
    }

    @Test func tabCompletesTheLongName() async {
        await begin()
        await connection.type("cat a\t\r")
        #expect(await recorder.wait(for: PracticeFiles.longName))
        #expect(await recorder.wait(for: "Well done!"))
    }

    @Test func tabTwiceShowsTheChoice() async {
        await begin()
        await connection.type("c\t\t")
        #expect(await recorder.wait(for: "cat  cd  clear  colors"))
    }

    @Test func controlCStopsPing() async {
        await begin()
        await connection.type("ping\r")
        #expect(await recorder.wait(for: "icmp_seq=1"))
        await connection.send([3])
        #expect(await recorder.wait(for: "0% packet loss"))
        await connection.type("whoami\r")
        #expect(await recorder.wait(for: "you\r\n"))
    }

    @Test func controlCStopsSleep() async {
        await begin()
        await connection.type("sleep 100\r")
        try? await Task.sleep(for: .milliseconds(100))
        await recorder.forget()
        await connection.send([3])
        #expect(await recorder.wait(2, for: "$ "))
    }

    @Test func cyrillicInPieces() async {
        await begin()
        for byte in "echo Здравей, свят".utf8 { await connection.send([byte]) }
        await connection.type("\r")
        #expect(await recorder.wait(for: "\r\nЗдравей, свят\r\n"))
    }

    @Test func historyWithArrows() async {
        await begin()
        await connection.type("echo first\r")
        await connection.type("echo second\r")
        await recorder.forget()
        await connection.type("\u{1B}[A\u{1B}OA\r")
        #expect(await recorder.wait(for: "\r\nfirst\r\n"))
    }

    @Test func sizeIsTold() async {
        await begin()
        await connection.type("stty size\r")
        #expect(await recorder.wait(for: "24 80\r\n"))
        await connection.resize(TerminalSize(columns: 60, rows: 40))
        await connection.type("stty size\r")
        #expect(await recorder.wait(for: "40 60\r\n"))
    }

    @Test func controlDLogsOut() async {
        await begin()
        await connection.send([4])
        #expect(await recorder.closed() == .ended(status: 0))
    }

    @Test func closing() async {
        await begin()
        await connection.close()
        #expect(await recorder.closed() == .closed)
    }

    @Test func nonsenseDoesNoHarm() async {
        await begin()
        var random = SystemRandomNumberGenerator()
        for _ in 0..<2000 {
            let length = Int.random(in: 1...12, using: &random)
            // Without 0x04 (log out) and 0x0D, 0x0A: we want to stay in the editor.
            let bytes = (0..<length).map { _ in UInt8.random(in: 0...255, using: &random) }.filter { ![4, 10, 13].contains($0) }
            await connection.send(bytes)
        }
        await connection.send([0x1B, 0x5B, 0x41, 3])
        await recorder.forget()
        await connection.type("\u{3}\u{3}echo alive\r")
        #expect(await recorder.wait(for: "\r\nalive\r\n"))
    }
}
