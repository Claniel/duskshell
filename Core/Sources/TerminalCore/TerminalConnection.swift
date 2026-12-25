/// The size of the terminal in letters, not in points.
public struct TerminalSize: Sendable, Equatable, Hashable, Codable {
    public var columns: Int
    public var rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
    }

    /// What is sent to a server: never zero, never absurd. A view that is being laid out
    /// may report 0 columns for a moment, and some programs divide by the width.
    var sane: TerminalSize {
        TerminalSize(columns: min(max(columns, 2), 2000), rows: min(max(rows, 1), 2000))
    }
}

public enum ConnectionEvent: Sendable, Equatable {
    /// Always the first event.
    case connecting
    /// The server showed a key that is new, or not the one from last time.
    /// Nothing secret has been sent yet. Waits for `answer(_:trust:)`.
    case hostKey(HostKeyQuestion)
    /// Logged in, the terminal is open.
    case ready
    /// Bytes for the terminal, exactly as the server sent them. May end in the middle of a letter.
    case output([UInt8])
    /// Always the last event. The stream ends after it.
    case closed(CloseReason)
}

/// One login, from `start` to `.closed`. To connect again, make a new one.
///
/// `events` is meant for one reader. A slow reader is safe: the server is made to wait
/// instead of filling the memory.
public protocol TerminalConnection: Sendable {
    var events: AsyncStream<ConnectionEvent> { get }
    func start(size: TerminalSize) async
    func send(_ bytes: [UInt8]) async
    func resize(_ size: TerminalSize) async
    func answer(_ question: HostKeyQuestion, trust: Bool) async
    /// What was typed on this server before. Only read when somebody wants to see it, and never stored: it can hold
    /// passwords.
    func history() async -> HistoryAnswer
    func close() async
}
