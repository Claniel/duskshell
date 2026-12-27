/// The programs that keep a session on the server while nobody looks at it.
public enum SessionProgram: Sendable, Equatable, Hashable { case screen, tmux }

public struct RunningSession: Sendable, Equatable {
    /// The shortest name that means only this one.
    public var name: String
    /// Other ways to call it: `1234.work` and `1234` for `work`.
    public var others: [String]
    /// Somebody is in it right now.
    public var isAttached: Bool

    public init(name: String, others: [String] = [], isAttached: Bool) {
        self.name = name
        self.others = others
        self.isAttached = isAttached
    }
}

/// Reads `screen -ls` and `tmux ls`.
extension SessionProgram {
    private static let sign = "=duskshell-sessions"

    var question: String {
        let list =
            switch self {
            case .screen: "screen -ls"
            case .tmux: "tmux ls"
            }
        return ServerScript.inShell(ServerScript.path + "echo \"\(Self.sign)\"; \(list) 2>/dev/null")
    }

    /// nil: the server ran something else.
    func read(_ output: [UInt8]) -> [RunningSession]? {
        guard let lines = ServerScript.answer(output, after: Self.sign)?.lines else { return nil }
        switch self {
        case .screen: return Self.screens(lines)
        case .tmux: return lines.compactMap(Self.tmux)
        }
    }

    /// `\t1234.work\t(12/26/26 18:19:20)\t(Attached)`
    private static func screens(_ lines: [String]) -> [RunningSession] {
        let found = lines.compactMap { line -> (number: String, name: String, isAttached: Bool)? in
            guard line.first?.isWhitespace == true, line.contains("("), !line.contains("(Dead"), !line.contains("(Remote"), !line.contains("(Unreachable"),
                !line.contains("(Private")
            else { return nil }
            guard let whole = line.split(whereSeparator: \.isWhitespace).first, let dot = whole.firstIndex(of: ".") else { return nil }
            let (number, name) = (String(whole[..<dot]), String(whole[whole.index(after: dot)...]))
            guard Int(number) != nil, isPlain(name) else { return nil }
            return (number, name, line.lowercased().contains("attached)"))
        }
        return found.map { one in
            let whole = "\(one.number).\(one.name)"
            // `screen` takes the beginning of a name too, but the whole name wins. Two with the same name need the number.
            let isTaken = found.contains { $0.number != one.number && $0.name == one.name }
            return RunningSession(name: isTaken ? whole : one.name, others: isTaken ? [one.number] : [whole, one.number], isAttached: one.isAttached)
        }
    }

    /// `work: 2 windows (created Sat Dec 26 18:19:20 2026) (attached)`
    private static func tmux(_ line: String) -> RunningSession? {
        guard let colon = line.firstIndex(of: ":"), line[colon...].contains(" window") else { return nil }
        let name = String(line[..<colon])
        guard isPlain(name) else { return nil }
        return RunningSession(name: name, isAttached: line.hasSuffix("(attached)"))
    }

    /// Can be typed as it is. A name with blanks or signs that mean something to the shell is left out.
    private static func isPlain(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 80 && name.first != "-" && name.allSatisfy { $0.isLetter || $0.isNumber || "._-+@%=/:,".contains($0) }
    }
}
