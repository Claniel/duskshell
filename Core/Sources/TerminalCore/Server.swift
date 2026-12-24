import Foundation

/// Where to connect and as whom. Contains nothing secret, may be saved anywhere.
public struct Server: Sendable, Hashable, Codable, Identifiable {
    public static let standardPort = 22

    public var id: UUID
    /// The name that the person gave it.
    public var name: String
    /// An address like `203.0.113.5`, `2001:db8::5` or `example.org`.
    public var host: String
    public var port: Int
    public var username: String
    /// The switch "Keep my work running": log in into a `tmux` session that survives a broken connection.
    public var keepWorkRunning: Bool
    /// The name of that `tmux` session. Two connections with the same name show the same session,
    /// and the newer one takes it over.
    public var sessionName: String

    public init(
        id: UUID = UUID(), name: String = "", host: String, port: Int = Server.standardPort, username: String,
        keepWorkRunning: Bool = false, sessionName: String = "phone"
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.username = username
        self.keepWorkRunning = keepWorkRunning
        self.sessionName = sessionName
    }
}

/// How to prove who one is. Printing it, logging it or looking at it with a mirror never shows the secret.
public enum Credentials: Sendable {
    case password(String)
    /// If the server wants a password in addition to the key, it can be given here.
    case key(SSHPrivateKey, password: String? = nil)
}

extension Credentials: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        switch self {
        case .password: "password (hidden)"
        case .key: "key (hidden)"
        }
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

/// Small packets that keep a quiet connection open and notice when it is dead.
public struct KeepAlive: Sendable, Equatable {
    /// How long it may be quiet before one is sent.
    public var interval: Duration
    /// After so many without any answer the connection counts as lost.
    public var unanswered: Int

    public init(interval: Duration, unanswered: Int = 3) {
        self.interval = interval
        self.unanswered = unanswered
    }

    /// Notices a dead connection within a minute.
    public static let standard = KeepAlive(interval: .seconds(15))
}
