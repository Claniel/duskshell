import NIOCore

/// What protects a connection, as both sides have agreed on it. Nothing in it is a guess.
public struct ConnectionFacts: Sendable, Equatable {
    /// How the two sides found a common secret, for example `curve25519-sha256`.
    public var keyExchange: String
    /// How everything is encrypted, for example `aes256-gcm@openssh.com`.
    public var cipher: String
    /// The key by which the server was recognised at this login.
    public var hostKey: HostKey
    /// Logged in with a key and not with a password.
    public var usesKey: Bool

    public init(keyExchange: String, cipher: String, hostKey: HostKey, usesKey: Bool) {
        self.keyExchange = keyExchange
        self.cipher = cipher
        self.hostKey = hostKey
        self.usesKey = usesKey
    }

    /// The name that people know: `AES-256-GCM`.
    public var cipherName: String {
        switch cipher {
        case "aes256-gcm@openssh.com": "AES-256-GCM"
        case "aes128-gcm@openssh.com": "AES-128-GCM"
        default: cipher
        }
    }

    /// `Curve25519`, `NIST P-256`.
    public var keyExchangeName: String {
        if keyExchange.hasPrefix("curve25519-") { return "Curve25519" }
        if let curve = ["nistp256": "NIST P-256", "nistp384": "NIST P-384", "nistp521": "NIST P-521"].first(where: { keyExchange.hasSuffix($0.key) }) {
            return curve.value
        }
        return keyExchange
    }
}

/// The ways to find a common secret that one side has offered, in its order.
struct KeyExchangeOffer: Equatable {
    var ways: [String]

    /// `message`: SSH_MSG_KEXINIT, from its number on (RFC 4253, section 7.1).
    init?(_ message: some Collection<UInt8>) {
        var body = ByteBuffer(bytes: message.prefix(16 * 1024))
        guard body.readInteger(as: UInt8.self) == SSHMessageNumber.keyExchangeInit, body.readSlice(length: 16) != nil,
            let names = body.readSSHText()
        else { return nil }
        ways = names.split(separator: ",").map(String.init)
    }

    /// The first one of the client that the server knows too. That is the rule by which both have to choose.
    static func agreed(client: KeyExchangeOffer?, server: KeyExchangeOffer?) -> String? {
        guard let client, let server else { return nil }
        return client.ways.first(where: server.ways.contains)
    }
}
