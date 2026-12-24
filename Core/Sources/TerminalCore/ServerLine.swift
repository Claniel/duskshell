/// Reads what people copy from a mail or a panel of their hosting: `ssh root@203.0.113.5 -p 2222`.
public struct ServerLine: Sendable, Equatable {
    public var username: String?
    public var host: String
    public var port: Int?

    public init(username: String? = nil, host: String, port: Int? = nil) {
        self.username = username
        self.host = host
        self.port = port
    }

    /// Options of `ssh` that are followed by a value.
    private static let withValue = Set("BbcDEeFIiJLlmOopQRSWw")

    /// nil if there is no address in it.
    public init?(_ text: String) {
        // Phones turn "-p" into "–p", and "--" into "—".
        var words = text.split(whereSeparator: \.isNewline).first.map(String.init)?
            .replacingOccurrences(of: ["\u{2013}", "\u{2014}", "\u{2212}"], with: "-")
            .split(whereSeparator: \.isWhitespace).map(String.init) ?? []
        while let first = words.first, ["$", "#", ">", "sudo"].contains(first) { words.removeFirst() }
        if let first = words.first?.lowercased(), first == "ssh" || first.hasSuffix("/ssh") { words.removeFirst() }

        var target: String?
        var username: String?
        var port: Int?
        var index = 0
        while index < words.count {
            let word = words[index]
            index += 1
            guard word.hasPrefix("-"), word.count > 1 else {
                // Everything after the address, except options, would be a command for the server.
                if target == nil { target = word }
                continue
            }
            guard let option = word.dropFirst().first(where: { Self.withValue.contains($0) }),
                let position = word.firstIndex(of: option)
            else { continue }
            var value = String(word[word.index(after: position)...])
            if value.isEmpty, index < words.count {
                value = words[index]
                index += 1
            }
            switch option {
            case "p": port = Self.port(value)
            case "l": username = value
            case "o":
                let parts = value.split(separator: "=", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { break }
                if parts[0].lowercased() == "port" { port = Self.port(parts[1]) }
                if parts[0].lowercased() == "user" { username = parts[1] }
            default: break
            }
        }

        guard var rest = target.map({ Substring($0) }) else { return nil }
        if let range = rest.range(of: "://") {
            guard rest[..<range.lowerBound].lowercased() == "ssh" else { return nil }
            rest = rest[range.upperBound...]
            if let slash = rest.firstIndex(of: "/") { rest = rest[..<slash] }
        }
        // The last one: a user name may contain an "@" itself.
        if let at = rest.lastIndex(of: "@") {
            username = String(rest[..<at])
            rest = rest[rest.index(after: at)...]
        }
        if rest.hasPrefix("[") {
            guard let close = rest.firstIndex(of: "]") else { return nil }
            let after = rest[rest.index(after: close)...]
            if after.hasPrefix(":") { port = Self.port(String(after.dropFirst())) ?? port }
            rest = rest[rest.index(after: rest.startIndex)..<close]
            guard rest.contains(":") else { return nil }
        } else if rest.filter({ $0 == ":" }).count == 1, let colon = rest.firstIndex(of: ":") {
            port = Self.port(String(rest[rest.index(after: colon)...])) ?? port
            rest = rest[..<colon]
        }
        let host = String(rest)
        guard Self.looksLikeHost(host) else { return nil }
        if username?.isEmpty == true { username = nil }
        self.init(username: username, host: host, port: port)
    }

    private static func port(_ text: String) -> Int? {
        guard let port = Int(text), (1...65535).contains(port) else { return nil }
        return port
    }

    private static func looksLikeHost(_ host: String) -> Bool {
        guard !host.isEmpty, host.utf8.count <= 253, let first = host.first, first != "-", first != "." else { return false }
        if host.contains(":") {
            // IPv6, perhaps with a zone: fe80::1%en0
            let address = host.split(separator: "%", maxSplits: 1)[0]
            return address.allSatisfy { $0.isHexDigit || $0 == ":" || $0 == "." }
        }
        return host.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." || $0 == "_" }
    }
}

extension String {
    fileprivate func replacingOccurrences(of these: [Character], with other: Character) -> String {
        String(map { these.contains($0) ? other : $0 })
    }

    fileprivate func split(whereSeparator isSeparator: (Character) -> Bool) -> [Substring] {
        self[...].split(omittingEmptySubsequences: true, whereSeparator: isSeparator)
    }
}
