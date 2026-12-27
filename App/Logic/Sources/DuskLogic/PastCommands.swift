import Foundation

/// What was typed on a server before, the most useful first. Lives in memory only, as long as the terminal is open.
public struct PastCommands: Sendable, Equatable {
    /// Each once. The newest is first, then the ones that are used most, and a newer use counts more than an old one.
    public private(set) var texts: [String] = []
    private var weights: [String: Double] = [:]
    /// Typed in this terminal. The shell on the server only writes them down when it ends.
    private var ownWeights: [String: Double] = [:]
    /// The newest last.
    private var order: [String: Int] = [:]
    private var count = 0

    public init(oldestFirst lines: [String] = []) {
        for (index, line) in lines.enumerated() {
            guard let line = Self.clean(line) else { continue }
            weights[line, default: 0] += 1 / (1 + Double(lines.count - 1 - index) / 50)
            order[line] = index
        }
        count = lines.count
        sort()
    }

    /// Read again after a new connection: what was typed here meanwhile stays.
    public mutating func replace(oldestFirst lines: [String]) {
        var new = PastCommands(oldestFirst: lines)
        for text in ownWeights.keys.sorted(by: { (order[$0] ?? 0) < (order[$1] ?? 0) }) { new.add(text) }
        self = new
    }

    public mutating func add(_ line: String) {
        // Shells leave out what begins with a blank. People use that for what nobody should find later.
        guard line.first != " ", let line = Self.clean(line) else { return }
        ownWeights[line, default: 0] += 1
        order[line] = count
        count += 1
        sort()
    }

    private mutating func sort() {
        func weight(_ text: String) -> Double { (weights[text] ?? 0) + (ownWeights[text] ?? 0) }
        texts = order.keys.sorted { a, b in
            let (first, second) = (weight(a), weight(b))
            return first == second ? (order[a] ?? 0) > (order[b] ?? 0) : first > second
        }
    }

    /// The newest of those that fit first, then the others by how much they are used.
    func fitting(_ start: String) -> [String] {
        let found = texts.filter { $0.hasPrefix(start) && $0 != start }
        guard let newest = found.max(by: { (order[$0] ?? 0) < (order[$1] ?? 0) }) else { return [] }
        return [newest] + found.filter { $0 != newest }
    }

    /// nil: nothing that one would want to see again.
    private static func clean(_ line: String) -> String? {
        let line = line.trimmingCharacters(in: .whitespaces)
        guard line.count > 1, line.count <= 300, !line.contains(where: { $0.isNewline || $0 == "\t" }), !SecretWords.are(in: line)
        else { return nil }
        return line
    }
}

/// Commands that look as if a password stood in them. They never become a suggestion: somebody may look over the shoulder.
public enum SecretWords {
    public static func are(in line: String) -> Bool {
        let small = line.lowercased()
        if words.contains(where: { small.contains($0) }) { return true }
        // https://name:password@example.org
        if let start = small.range(of: "://") {
            let address = small[start.upperBound...].prefix { !$0.isWhitespace && $0 != "/" }
            if let at = address.lastIndex(of: "@"), address[..<at].contains(":") { return true }
        }
        let parts = small.split(separator: " ")
        // `mysql -psecret`, `curl -u name:secret`, `redis-cli -a secret`
        if small.contains("mysql") || small.contains("mariadb") {
            if parts.contains(where: { $0.hasPrefix("-p") && $0.count > 2 && !$0.hasPrefix("-p=") }) { return true }
        }
        if parts.contains(where: { $0.hasPrefix("curl") || $0.hasPrefix("wget") }), small.contains(" -u") || small.contains("--user") { return true }
        return small.contains("redis-cli") && parts.contains("-a")
    }

    private static let words = [
        "password", "passwd=", "passphrase", "passwort", "pwd=", "pass=", "secret", "token", "api_key", "apikey", "api-key", "access_key", "private_key",
        "sshpass", "credential", "bearer", "authorization", "chpasswd", "парол",
    ]
}
