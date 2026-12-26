/// What was typed on a server before.
public enum HistoryAnswer: Sendable, Equatable {
    /// The newest first, each one once. Never empty.
    case commands([String])
    /// The shell has not written anything down yet.
    case nothing
    /// The server allows only one channel, only one command, or does not let us read the file.
    case notAllowed
    /// Not connected, or it took too long.
    case noAnswer
}

/// The files in which shells write down what was typed. They can hold passwords, so what is read here is shown and
/// forgotten: nothing of it may be stored or logged.
enum ShellHistory {
    /// More than anybody scrolls through on a phone.
    static let mostBytes = 262_144
    static let mostCommands = 1000
    private static let sign = "=duskshell-history"

    enum Shell: String { case bash, zsh, fish }

    /// Looks for the file of the shell that the person uses, then for the others. In `sh`, because that shell may be
    /// fish or csh, which read this differently. No single quotes and no exclamation marks inside.
    static let question: String = {
        let zsh = "t zsh \"${ZDOTDIR:-$HOME}/.zsh_history\"; t zsh \"$HOME/.zhistory\"; t zsh \"$HOME/.histfile\""
        let fish = "t fish \"${XDG_DATA_HOME:-$HOME/.local/share}/fish/fish_history\""
        let script = [
            "d=",
            "t() { if [ -r \"$2\" ] && [ -s \"$2\" ]; then echo \"\(sign) $1\"; tail -c \(mostBytes) \"$2\"; exit 0; "
                + "elif [ -s \"$2\" ]; then d=1; fi; }",
            "case \"${SHELL##*/}\" in zsh) \(zsh);; fish) \(fish);; csh|tcsh) t bash \"$HOME/.history\";; esac",
            "t bash \"$HOME/.bash_history\"", zsh, fish, "t bash \"$HOME/.ash_history\"", "t bash \"$HOME/.sh_history\"",
            "echo \"\(sign) ${d:+denied}\"",
        ]
        return "exec sh -c '\(script.joined(separator: "; "))'"
    }()

    static func read(_ output: [UInt8]) -> HistoryAnswer {
        switch find(output) {
        case .nothing: return .nothing
        case .notAllowed: return .notAllowed
        case .file(let bytes, let shell):
            let found = newestFirst(commands(bytes, shell))
            return found.isEmpty ? .nothing : .commands(found)
        }
    }

    /// Every line as often as it was typed, the oldest first. nil: it cannot be read.
    static func all(_ output: [UInt8]) -> [String]? {
        switch find(output) {
        case .nothing: []
        case .notAllowed: nil
        case .file(let bytes, let shell): commands(bytes, shell)
        }
    }

    private enum Found {
        case file([UInt8], Shell)
        case nothing, notAllowed
    }

    private static func find(_ output: [UInt8]) -> Found {
        // Files like .bashrc may print something of their own before it.
        let sign = Array(Self.sign.utf8)
        var start = 0
        while start < output.count {
            let end = output[start...].firstIndex(of: 0x0A) ?? output.count
            let line = output[start..<end]
            if line.starts(with: sign) {
                let word = String(decoding: line.dropFirst(sign.count), as: UTF8.self)
                    .split(whereSeparator: \.isWhitespace).first.map(String.init)
                guard let word else { return .nothing }
                guard let shell = Shell(rawValue: word) else { return .notAllowed }
                var rest = output[min(end + 1, output.count)...]
                if rest.count >= mostBytes {
                    // Cut in the middle of a line.
                    rest = rest.drop { $0 != 0x0A }.dropFirst()
                }
                return .file(Array(rest), shell)
            }
            start = end + 1
        }
        // It ran something else than what we asked for.
        return .notAllowed
    }

    static func newestFirst(_ commands: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for command in commands.reversed() {
            let clean = command.trimmed
            guard !clean.isEmpty, seen.insert(clean).inserted else { continue }
            result.append(clean)
            if result.count == mostCommands { break }
        }
        return result
    }

    /// The oldest first, as in the file.
    static func commands(_ bytes: [UInt8], _ shell: Shell) -> [String] {
        switch shell {
        case .bash: return bash(lines(bytes))
        case .zsh: return zsh(lines(plain(bytes)))
        case .fish: return fish(lines(bytes))
        }
    }

    private static func lines(_ bytes: [UInt8]) -> [String] {
        bytes.split(separator: 0x0A, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }

    /// One line for each command. If the person has switched on the time, `#1766600000` stands before each one, and a
    /// command may then have several lines.
    private static func bash(_ lines: [String]) -> [String] {
        var result: [String] = []
        var entry: [String]?
        func isTime(_ line: String) -> Bool {
            guard line.first == "#" else { return false }
            let number = line.dropFirst().drop { $0 == "+" }
            return (9...11).contains(number.utf8.count) && number.utf8.allSatisfy { (0x30...0x39).contains($0) }
        }
        func finish() {
            guard let lines = entry else { return }
            // Longer than any command: the time was switched off again, and these are single ones.
            if lines.count > 40 { result += lines } else { result.append(lines.joined(separator: "\n")) }
        }
        for line in lines {
            if isTime(line) {
                finish()
                entry = []
            } else if entry != nil {
                entry?.append(line)
            } else {
                result.append(line)
            }
        }
        finish()
        return result
    }

    /// Plain, or `: 1766600000:0;command`. A line that ends with a backslash goes on in the next one.
    private static func zsh(_ lines: [String]) -> [String] {
        var result: [String] = []
        var begun: String?
        for line in lines {
            var text = line
            if begun == nil, text.hasPrefix(": "), let semicolon = text.firstIndex(of: ";") {
                let time = text[text.index(text.startIndex, offsetBy: 2)..<semicolon]
                if time.contains(":"), time.allSatisfy({ $0.isNumber || $0 == ":" || $0 == " " }) {
                    text = String(text[text.index(after: semicolon)...])
                }
            }
            let whole = (begun.map { $0 + "\n" } ?? "") + text
            if whole.hasSuffix("\\") {
                begun = String(whole.dropLast())
            } else {
                begun = nil
                result.append(whole)
            }
        }
        if let begun { result.append(begun) }
        return result
    }

    /// zsh writes some bytes as 0x83 and the byte with one bit turned round. Cyrillic letters are full of them.
    private static func plain(_ bytes: [UInt8]) -> [UInt8] {
        var result: [UInt8] = []
        result.reserveCapacity(bytes.count)
        var isTurned = false
        for byte in bytes {
            if isTurned {
                result.append(byte ^ 0x20)
                isTurned = false
            } else if byte == 0x83 {
                isTurned = true
            } else {
                result.append(byte)
            }
        }
        return result
    }

    /// `- cmd: git status`, below it the time and the paths.
    private static func fish(_ lines: [String]) -> [String] {
        lines.compactMap { line in
            guard line.hasPrefix("- cmd: ") else { return nil }
            var result = ""
            var isEscaped = false
            for letter in line.dropFirst(7) {
                if isEscaped {
                    result.append(letter == "n" ? "\n" : letter)
                    isEscaped = false
                } else if letter == "\\" {
                    isEscaped = true
                } else {
                    result.append(letter)
                }
            }
            return result
        }
    }
}

extension String {
    fileprivate var trimmed: String {
        guard let first = firstIndex(where: { !$0.isWhitespace }), let last = lastIndex(where: { !$0.isWhitespace })
        else { return "" }
        return String(self[first...last])
    }
}
