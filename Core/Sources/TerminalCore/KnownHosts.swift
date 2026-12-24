import Foundation

/// Remembers the keys of servers. Host keys are public, this needs no Keychain.
public protocol KnownHosts: Sendable {
    func key(host: String, port: Int) async -> HostKey?
    func remember(_ key: HostKey, host: String, port: Int) async
    func forget(host: String, port: Int) async
}

/// Only for as long as it lives. For tests and previews.
public actor TemporaryKnownHosts: KnownHosts {
    private var keys: [String: HostKey]

    public init() { keys = [:] }

    public func key(host: String, port: Int) -> HostKey? { keys[KnownHostsFile.name(host, port)] }
    public func remember(_ key: HostKey, host: String, port: Int) { keys[KnownHostsFile.name(host, port)] = key }
    public func forget(host: String, port: Int) { keys[KnownHostsFile.name(host, port)] = nil }
}

/// A file with one line per server, in the format of OpenSSH's `known_hosts`.
public actor KnownHostsFile: KnownHosts {
    private let url: URL
    private var keys: [String: HostKey]

    /// A missing file is an empty one. Lines that make no sense are skipped.
    public init(url: URL) {
        self.url = url
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        keys = Self.parse(text)
    }

    public func key(host: String, port: Int) -> HostKey? { keys[Self.name(host, port)] }

    public func remember(_ key: HostKey, host: String, port: Int) {
        keys[Self.name(host, port)] = key
        save()
    }

    public func forget(host: String, port: Int) {
        keys[Self.name(host, port)] = nil
        save()
    }

    private func save() {
        let text = keys.sorted { $0.key < $1.key }
            .map { "\($0.key) \($0.value.algorithm) \($0.value.base64)\n" }.joined()
        try? Data(text.utf8).write(to: url, options: .atomic)
    }

    /// `example.org` on port 22, `[example.org]:2222` on any other, as OpenSSH writes it.
    static func name(_ host: String, _ port: Int) -> String {
        let host = host.lowercased()
        return port == Server.standardPort ? host : "[\(host)]:\(port)"
    }

    static func parse(_ text: String) -> [String: HostKey] {
        var result: [String: HostKey] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 3, !parts[0].hasPrefix("#"), !parts[0].hasPrefix("@"),
                Data(base64Encoded: String(parts[2])) != nil
            else { continue }
            for name in parts[0].split(separator: ",") {
                result[String(name)] = HostKey(algorithm: String(parts[1]), base64: String(parts[2]))
            }
        }
        return result
    }
}
