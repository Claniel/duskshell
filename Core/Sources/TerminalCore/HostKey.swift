import Crypto
import Foundation

/// The public key by which a server is recognised.
public struct HostKey: Sendable, Hashable, Codable {
    /// `ssh-ed25519`, `ecdsa-sha2-nistp256`, ...
    public var algorithm: String
    /// The key in base64, as it stands in a `known_hosts` file.
    public var base64: String

    public init(algorithm: String, base64: String) {
        self.algorithm = algorithm
        self.base64 = base64
    }

    /// `SHA256:...`, the same text that `ssh-keygen -lf` prints on the server.
    public var fingerprint: String {
        guard let data = Data(base64Encoded: base64) else { return "SHA256:?" }
        let digest = Data(SHA256.hash(data: data)).base64EncodedString()
        return "SHA256:" + digest.prefix { $0 != "=" }
    }

    /// `Ed25519`, `ECDSA`: the name that `ssh-keygen -lf` prints in brackets.
    public var kind: String {
        if algorithm.hasPrefix("ssh-ed25519") { return "Ed25519" }
        if algorithm.hasPrefix("ecdsa-") { return "ECDSA" }
        return algorithm
    }
}

public struct HostKeyQuestion: Sendable, Equatable, Hashable, Identifiable {
    public enum Kind: Sendable, Equatable, Hashable {
        /// Never been here before.
        case new
        /// The server used to have another key. Either it was reinstalled, or somebody stands in between.
        case changed(old: HostKey)
    }

    public let id: UUID
    public let host: String
    public let port: Int
    public let key: HostKey
    public let kind: Kind

    public init(id: UUID = UUID(), host: String, port: Int, key: HostKey, kind: Kind) {
        self.id = id
        self.host = host
        self.port = port
        self.key = key
        self.kind = kind
    }

    public var isChanged: Bool {
        if case .changed = kind { return true }
        return false
    }
}
