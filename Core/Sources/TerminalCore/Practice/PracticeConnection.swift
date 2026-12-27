/// A server that lives in the app: for people who have none yet, and for the reviewers of the App Store.
/// It uses no network.
public actor PracticeConnection: TerminalConnection {
    public nonisolated let events: AsyncStream<ConnectionEvent>
    private let queue = EventQueue()
    private var shell: PracticeShell?
    private var clock: Task<Void, Never>?
    private var clockRound = 0
    private var isOver = false

    public init() {
        events = queue.stream
    }

    deinit {
        clock?.cancel()
        queue.finish()
    }

    public func start(size: TerminalSize) {
        guard shell == nil, !isOver else { return }
        var new = PracticeShell(size: size)
        queue.push(.connecting)
        queue.push(.ready)
        write(new.start())
        shell = new
    }

    public func send(_ bytes: [UInt8]) {
        change { $0.input(bytes) }
    }

    public func resize(_ size: TerminalSize) {
        change { $0.resize(size) }
    }

    /// There is no host key here, so there is never a question.
    public func answer(_ question: HostKeyQuestion, trust: Bool) {}

    public func history() -> HistoryAnswer {
        guard let shell, !isOver else { return .noAnswer }
        return .commands(ShellHistory.newestFirst(shell.typed))
    }

    public func typedBefore() -> [String]? {
        guard let shell, !isOver else { return nil }
        return shell.typed
    }

    public func sessions(of program: SessionProgram) -> [RunningSession]? {
        guard shell != nil, !isOver else { return nil }
        return program == .screen ? PracticeShell.screens : []
    }

    /// Nobody else is here.
    public func surroundings() -> Surroundings { .nothingShared }
    public func fit(_ screen: SharedScreen) -> FitAnswer { .cannot }
    public func giveSizeBack(_ screen: SharedScreen) {}

    /// Nothing leaves the phone, so there is nothing to encrypt.
    public func facts() -> ConnectionFacts? { nil }

    public func close() {
        finish(.closed)
    }

    private func change(_ action: (inout PracticeShell) -> String) {
        guard var now = shell, !isOver else { return }
        let tickBefore = now.nextTick
        write(action(&now))
        shell = now
        if let status = now.exitStatus {
            finish(.ended(status: status))
        } else if now.nextTick != tickBefore {
            wind(now.nextTick)
        }
    }

    private func write(_ text: String) {
        if !text.isEmpty { queue.push(.output(Array(text.utf8))) }
    }

    private func finish(_ reason: CloseReason) {
        guard !isOver else { return }
        isOver = true
        clock?.cancel()
        clock = nil
        shell = nil
        queue.push(.closed(reason))
    }

    /// Sets the clock for something that runs by itself, or stops it.
    private func wind(_ delay: Duration?) {
        clock?.cancel()
        clock = nil
        clockRound += 1
        guard let delay else { return }
        clock = Task { [weak self, clockRound] in
            try? await Task.sleep(for: delay)
            await self?.tick(clockRound)
        }
    }

    private func tick(_ round: Int) {
        guard round == clockRound, var now = shell, !isOver else { return }
        write(now.tick())
        shell = now
        wind(now.nextTick)
    }
}
