import Foundation
import NIOCore
import NIOPosix
import Testing

@testable import TerminalCore

@Suite struct LoginPlanTests {
    private func failed(_ methods: String, partial: Bool = false) -> LoginFailure {
        LoginFailure(methods: methods.split(separator: ",").map(String.init), partial: partial)
    }

    @Test func wrongPasswordIsTriedOnlyOnce() {
        var plan = LoginPlan(hasKey: false, hasPassword: true)
        #expect(plan.next(after: nil) == .ask)
        #expect(plan.next(after: failed("publickey,password,keyboard-interactive")) == .password)
        #expect(plan.next(after: failed("publickey,password,keyboard-interactive")) == .giveUp(.wrongPassword))
    }

    @Test func passwordThroughQuestions() {
        var plan = LoginPlan(hasKey: false, hasPassword: true)
        _ = plan.next(after: nil)
        #expect(plan.next(after: failed("publickey,keyboard-interactive")) == .interactive)
        #expect(plan.next(after: failed("publickey,keyboard-interactive")) == .giveUp(.wrongPassword))
    }

    @Test func onlyKeys() {
        var plan = LoginPlan(hasKey: false, hasPassword: true)
        _ = plan.next(after: nil)
        #expect(plan.next(after: failed("publickey,gssapi-with-mic")) == .giveUp(.passwordNotAllowed))
    }

    @Test func keyAndThenPassword() {
        var plan = LoginPlan(hasKey: true, hasPassword: true)
        _ = plan.next(after: nil)
        #expect(plan.next(after: failed("publickey")) == .key)
        #expect(plan.next(after: failed("password", partial: true)) == .password)
        #expect(plan.next(after: failed("password")) == .giveUp(.wrongPassword))
    }

    @Test func keyIsNotEnough() {
        var plan = LoginPlan(hasKey: true, hasPassword: false)
        _ = plan.next(after: nil)
        _ = plan.next(after: failed("publickey"))
        #expect(plan.next(after: failed("password", partial: true)) == .giveUp(.moreStepsNeeded))
    }

    @Test func unknownKeyNeverSendsThePassword() {
        var plan = LoginPlan(hasKey: true, hasPassword: true)
        _ = plan.next(after: nil)
        #expect(plan.next(after: failed("publickey,password")) == .key)
        #expect(plan.next(after: failed("publickey,password")) == .giveUp(.keyNotAccepted))
    }

    @Test func passwordAndThenACode() {
        var plan = LoginPlan(hasKey: false, hasPassword: true)
        _ = plan.next(after: nil)
        _ = plan.next(after: failed("password"))
        #expect(plan.next(after: failed("keyboard-interactive", partial: true)) == .interactive)
        #expect(plan.passwordIsDone)
    }

    @Test func whichQuestionThePasswordAnswers() {
        #expect(LoginPrompt(text: "Password: ", isSecret: true).wantsPassword)
        #expect(LoginPrompt(text: "(ivan@host) Парола: ", isSecret: true).wantsPassword)
        #expect(!LoginPrompt(text: "Verification code: ", isSecret: true).wantsPassword)
        #expect(!LoginPrompt(text: "New password: ", isSecret: true).wantsPassword)
        #expect(!LoginPrompt(text: "Username: ", isSecret: false).wantsPassword)
    }

    @Test func questionsOfAServerThatLies() {
        var message = ByteBuffer(bytes: [60])
        message.writeSSHText("")
        message.writeSSHText("")
        message.writeSSHText("")
        message.writeInteger(UInt32.max)
        #expect(Wire.questions(in: message) == nil)
        for _ in 0..<5000 {
            _ = Wire.questions(in: ByteBuffer(bytes: [60] + (0..<Int.random(in: 0...40)).map { _ in UInt8.random(in: 0...3) }))
        }
    }
}

@Suite struct ReconnectTests {
    @Test func neverByItselfBeforeTheFirstLogin() {
        var policy = ReconnectPolicy()
        #expect(policy.decide(after: .noAnswer) == .stop)
        #expect(policy.decide(after: .lost) == .stop)
    }

    @Test func pausesGrowAndThenItGivesUp() {
        var policy = ReconnectPolicy()
        policy.isReady()
        var pauses: [Duration] = []
        while case .again(let pause) = policy.decide(after: .lost) { pauses.append(pause) }
        #expect(pauses.first == .zero)
        #expect(pauses == pauses.sorted())
        #expect(pauses.count == 24)
        policy.refresh()
        #expect(policy.decide(after: .noInternet) == .again(after: .zero))
    }

    @Test func neverAfterAWrongPasswordOrAnotherKeyOrTheEnd() {
        for reason in [CloseReason.wrongPassword, .hostKeyChanged, .ended(status: 0), .closed, .keyNotAccepted, .unsupported] {
            var policy = ReconnectPolicy()
            policy.isReady()
            #expect(policy.decide(after: reason) == .stop, "\(reason)")
        }
    }
}

@Suite struct KnownHostsTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("known-\(UUID())")
    let key = HostKey(algorithm: "ssh-ed25519", base64: "AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl")

    /// The key of github.com and its fingerprint, as GitHub publishes them.
    @Test func fingerprint() {
        #expect(key.fingerprint == "SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU")
        #expect(key.kind == "Ed25519")
        #expect(HostKey(algorithm: "x", base64: "?").fingerprint == "SHA256:?")
    }

    @Test func staysInTheFile() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let hosts = KnownHostsFile(url: url)
        #expect(await hosts.key(host: "example.org", port: 22) == nil)
        await hosts.remember(key, host: "Example.org", port: 22)
        await hosts.remember(key, host: "2001:db8::5", port: 2222)
        let again = KnownHostsFile(url: url)
        #expect(await again.key(host: "example.org", port: 22) == key)
        #expect(await again.key(host: "2001:db8::5", port: 2222) == key)
        #expect(await again.key(host: "example.org", port: 2222) == nil)
        #expect(try String(contentsOf: url, encoding: .utf8).contains("[2001:db8::5]:2222 ssh-ed25519 AAAA"))
        await again.forget(host: "example.org", port: 22)
        #expect(await KnownHostsFile(url: url).key(host: "example.org", port: 22) == nil)
    }

    @Test func damagedLinesAreSkipped() {
        let hosts = KnownHostsFile.parse("# note\n\nbroken\na,b ssh-ed25519 \(key.base64) comment\n@revoked c x y\nd ssh-ed25519 !!!\n")
        #expect(hosts == ["a": key, "b": key])
    }
}

@Suite struct EventQueueTests {
    @Test func keepsTheOrderAndEndsAfterClosed() async {
        let queue = EventQueue()
        queue.push(.connecting)
        queue.push(.output([1]))
        queue.push(.output([2, 3]))
        queue.push(.ready)
        queue.push(.output([4]))
        queue.push(.closed(.lost))
        queue.push(.output([5]))
        var events: [ConnectionEvent] = []
        for await event in queue.stream { events.append(event) }
        #expect(events == [.connecting, .output([1, 2, 3]), .ready, .output([4]), .closed(.lost)])
    }

    @Test func saysWhenItIsFullAndWhenThereIsRoom() async {
        let queue = EventQueue()
        let room = Counter()
        queue.onRoom { room.add() }
        let piece = [UInt8](repeating: 7, count: 32 * 1024)
        for _ in 0..<15 { queue.push(.output(piece)) }
        #expect(!queue.isFull)
        queue.push(.output(piece))
        #expect(queue.isFull)
        var total = 0
        while total < 16 * piece.count, case .output(let bytes)? = await queue.next() {
            total += bytes.count
            if total < 16 * piece.count - EventQueue.lowWater { #expect(queue.isFull && room.value == 0) }
        }
        #expect(total == 16 * piece.count)
        #expect(!queue.isFull)
        #expect(room.value == 1)
    }

    @Test func aCancelledReaderIsLetGo() async {
        let queue = EventQueue()
        let reader = Task { await queue.next() }
        try? await Task.sleep(for: .milliseconds(30))
        reader.cancel()
        #expect(await reader.value == nil)
        queue.push(.ready)
        #expect(await queue.next() == .ready)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func add() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}

@Suite struct TmuxWordsTests {
    @Test func readsTheAnswer() {
        #expect(KeepWorkRunning.read("Hello\n=nonsense\n=tmux 3.5a\n", username: "me") == .tmux(major: 3, minor: 5))
        #expect(KeepWorkRunning.read("=tmux 1.8\n", username: "me") == .tmux(major: 1, minor: 8))
        #expect(KeepWorkRunning.read("=tmux master\n", username: "me") == .tmux(major: 99, minor: 0))
        #expect(KeepWorkRunning.read("=tmux next-3.6\n", username: "me") == .tmux(major: 3, minor: 6))
        #expect(KeepWorkRunning.read("=apt-get\n", username: "me") == .missing(install: "sudo apt install tmux"))
        #expect(KeepWorkRunning.read("=dnf\r\n", username: "root") == .missing(install: "dnf install tmux"))
        #expect(KeepWorkRunning.read("=\n", username: "me") == .missing(install: nil))
        #expect(KeepWorkRunning.read("This account is not available", username: "me") == .unknown)
    }

    @Test func theNameCannotBreakOut() {
        #expect(KeepWorkRunning.safeName("a'; rm -rf / #") == "arm-rf")
        #expect(KeepWorkRunning.safeName("-x") == "x")
        #expect(KeepWorkRunning.safeName("работа") == "phone")
        #expect(KeepWorkRunning.safeName("") == "phone")
    }
}
