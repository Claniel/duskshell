import NIOCore
import NIOPosix

/// A terminal on a real server.
public final class SSHConnection: TerminalConnection {
    /// Gets the questions of the server that the saved password does not answer (a code from another device, for
    /// example) and returns one answer for each, or nil to stop.
    public typealias Ask = @Sendable ([LoginPrompt]) async -> [String]?

    /// One thread is plenty for the terminals of one person. It never ends, as the app says.
    private static let threads = MultiThreadedEventLoopGroup(numberOfThreads: 1)

    public let events: AsyncStream<ConnectionEvent>
    let queue: EventQueue
    private let settings: SSHDriver.Settings
    let driver: NIOLoopBoundBox<SSHDriver?>

    public convenience init(
        server: Server, credentials: Credentials, knownHosts: any KnownHosts, keepAlive: KeepAlive? = .standard,
        language: CoreLanguage = .current, ask: Ask? = nil
    ) {
        self.init(
            SSHDriver.Settings(
                server: server, credentials: credentials, knownHosts: knownHosts, keepAlive: keepAlive,
                language: language, ask: ask))
    }

    init(_ settings: SSHDriver.Settings) {
        self.settings = settings
        queue = EventQueue()
        events = queue.stream
        driver = NIOLoopBoundBox.makeEmptyBox(valueType: SSHDriver.self, eventLoop: Self.threads.next())
    }

    deinit {
        let queue = queue
        driver.eventLoop.execute { [driver] in
            driver.value?.close()
            driver.value = nil
            queue.finish()
        }
    }

    /// A new connection to the same server with the same login, for after `.closed`.
    public func again() -> SSHConnection { SSHConnection(settings) }

    public func start(size: TerminalSize) async {
        driver.eventLoop.execute { [driver, settings, queue] in
            guard driver.value == nil else { return }
            let new = SSHDriver(settings: settings, queue: queue, loop: driver.eventLoop)
            driver.value = new
            new.start(size: size)
        }
    }

    public func send(_ bytes: [UInt8]) async {
        driver.eventLoop.execute { [driver] in driver.value?.send(bytes) }
    }

    public func resize(_ size: TerminalSize) async {
        driver.eventLoop.execute { [driver] in driver.value?.resize(size) }
    }

    public func answer(_ question: HostKeyQuestion, trust: Bool) async {
        driver.eventLoop.execute { [driver] in driver.value?.answer(question, trust: trust) }
    }

    public func close() async {
        driver.eventLoop.execute { [driver, queue] in
            guard let value = driver.value else { return queue.push(.closed(.closed)) }
            value.close()
        }
    }

    /// For the moment when the app comes back to the front: asks the server for a sign of life now, and closes with
    /// `.lost` if none comes in time. Without this a dead connection is only noticed after the keep alive packets.
    public func check(within limit: Duration = .seconds(4)) async {
        driver.eventLoop.execute { [driver] in driver.value?.check(within: limit) }
    }
}
