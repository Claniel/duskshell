/// The rest of a line that somebody has begun to type.
public struct Suggestion: Sendable, Equatable, Hashable, Identifiable {
    /// The whole line, as it stands there after the tap.
    public let line: String
    /// What the tap types.
    public let rest: String
    /// What the chip shows: the word that is being typed and what comes after it.
    public let label: String
    /// So many letters of the label stand on the prompt already.
    public let typed: Int

    public var id: String { line }

    /// What is left to type if somebody was faster than the screen. nil: it does not fit any more.
    public func rest(behind typed: String) -> String? {
        line.hasPrefix(typed) && line != typed ? String(line.dropFirst(typed.count)) : nil
    }
}

/// A session of `screen` or `tmux` that runs on the server right now.
public struct RunningName: Sendable, Equatable {
    public var name: String
    /// Other ways to call the same one, for example with its number.
    public var others: [String]
    public var isAttached: Bool

    public init(name: String, others: [String] = [], isAttached: Bool) {
        self.name = name
        self.others = others
        self.isAttached = isAttached
    }
}

/// The line has come to the place where the name of a running session belongs.
public struct NameQuestion: Sendable, Equatable {
    public enum Program: Sendable, Equatable { case screen, tmux }
    public let program: Program
    /// Everything before the name, with the blank.
    let head: String
    /// The beginning of the name.
    let begun: String
    /// `screen -r` only takes sessions that nobody is in.
    let wantsFree: Bool
    /// The name may be a new one, `screen -S web`.
    let mayBeNew: Bool

    public init?(_ line: String) {
        var words = line.split(separator: " ").map(String.init)
        guard let first = words.first, words.count > 1, let program: Program = ["screen": .screen, "tmux": .tmux][first] else { return nil }
        words.removeFirst()
        var begun = ""
        var head = line
        if !line.hasSuffix(" ") {
            if let last = words.last, !last.hasPrefix("-") {
                guard words.count > 1 else { return nil }
                begun = last
                head = String(line.dropLast(last.count))
                words.removeLast()
            } else {
                head += " "
            }
        }
        switch program {
        case .screen:
            let letters = words.map { $0.dropFirst() }.joined()
            guard words.allSatisfy({ $0.hasPrefix("-") && $0.count > 1 }), letters.allSatisfy({ "dDrRxS".contains($0) }), !letters.isEmpty
            else { return nil }
            mayBeNew = letters.contains("S")
            wantsFree = !letters.contains { "dDxS".contains($0) }
        case .tmux:
            guard let command = words.first, words.count > 1, words.last == "-t", Self.commands.contains(command),
                words.dropFirst().allSatisfy({ $0.hasPrefix("-") })
            else { return nil }
            mayBeNew = false
            wantsFree = false
        }
        self.program = program
        self.head = head
        self.begun = begun
    }

    private static let commands: Set<String> = [
        "a", "at", "att", "attach", "attach-session", "switch", "switchc", "switch-client", "has", "has-session", "kill-session", "rename-session",
        "lsw", "list-windows", "list-clients", "lsc",
    ]
}

/// What the server has said about the running sessions.
public enum RunningNames: Sendable, Equatable {
    /// Asked, no answer yet. Nothing else is suggested meanwhile, it would only be there for a moment.
    case asked
    case known([RunningName])
    /// It cannot be asked, or does not have the program.
    case unknown
}

public enum Suggestions {
    /// How many there are at most.
    public static let most = 3
    /// One letter could be anything.
    private static let fewestLetters = 2

    /// The best ones for the line that stands behind the prompt: sessions that are running, the saved commands, what was
    /// typed before, and at last what many people type.
    public static func find(for line: String, names: RunningNames = .unknown, saved: [String] = [], past: PastCommands = PastCommands()) -> [Suggestion] {
        let blanks = line.prefix { $0 == " " }.count
        let typed = String(line.dropFirst(blanks))
        guard typed.filter({ $0 != " " }).count >= fewestLetters else { return [] }

        var found: [Suggestion] = []
        var taken: Set<String> = [typed.trimmed]
        func add(_ whole: String, label: String? = nil, typed known: Int? = nil) {
            guard found.count < most, whole.hasPrefix(typed), taken.insert(whole.trimmed).inserted else { return }
            let rest = String(whole.dropFirst(typed.count))
            let word = typed.lastIndex(of: " ").map { typed.distance(from: typed.startIndex, to: $0) + 1 } ?? 0
            found.append(
                Suggestion(
                    line: String(line.prefix(blanks)) + whole, rest: rest, label: label ?? String(whole.dropFirst(word)),
                    typed: known ?? typed.count - word))
        }

        let question = NameQuestion(typed)
        var isGone: (String) -> Bool = { _ in false }
        if let question {
            switch names {
            case .asked: return []
            case .known(let running):
                let sorted = running.enumerated().sorted { a, b in
                    // Behind `-r` those that are free come first, otherwise those that somebody is in.
                    let (first, second) = (a.element.isAttached != question.wantsFree, b.element.isAttached != question.wantsFree)
                    return first == second ? a.offset < b.offset : first
                }.map(\.element)
                for one in sorted where one.name.hasPrefix(question.begun) {
                    add(question.head + one.name, label: one.name, typed: question.begun.count)
                }
                if !question.mayBeNew {
                    let all = Set(running.flatMap { [$0.name] + $0.others })
                    isGone = { whole in
                        guard whole.hasPrefix(question.head) else { return false }
                        return !all.contains(String(whole.dropFirst(question.head.count).prefix { $0 != " " }))
                    }
                    // All ways to call a session that is there already.
                    for one in running where found.contains(where: { $0.label == one.name }) {
                        for other in one.others { taken.insert((question.head + other).trimmed) }
                    }
                }
            case .unknown: break
            }
        }
        for whole in saved.reversed() where whole.count <= 300 && !whole.contains(where: \.isNewline) && !isGone(whole) { add(whole) }
        for whole in past.fitting(typed) where !isGone(whole) { add(whole) }
        for whole in CommonCommands.all where !isGone(whole) { add(whole) }
        return found
    }
}

/// What many people type on a server. Nothing here can do harm: a tap does not run it, but the next one on Return would.
enum CommonCommands {
    static let all = plain + admin.flatMap { ["sudo " + $0, $0] }

    private static let plain = [
        "ls -la", "cd ..", "cd /var/log", "cd /var/www", "cat /etc/os-release", "clear", "exit", "history", "whoami",
        "screen -ls", "screen -x", "screen -r", "screen -d -r", "screen -S",
        "tmux ls", "tmux attach -t", "tmux new -s",
        "htop", "top", "df -h", "du -sh *", "free -h", "uptime", "ps aux", "ps aux | grep", "who", "date",
        "tail -f", "less", "grep -r", "find . -name", "nano", "vim", "mkdir -p", "tar -xzf", "chmod +x",
        "ping -c 4", "ip a", "ss -tulpn", "curl -I",
        "git status", "git pull", "git log --oneline", "git diff",
        "docker ps", "docker logs -f", "docker compose ps", "docker compose up -d", "docker compose logs -f", "docker stats",
        "systemctl status", "journalctl -f", "journalctl -u", "crontab -l", "npm install", "npm run", "pm2 list", "pm2 logs",
    ]
    private static let admin = [
        "apt update", "apt upgrade", "apt install", "dnf upgrade", "dnf install", "pacman -Syu", "systemctl restart", "systemctl reload",
        "systemctl list-units --failed", "nginx -t", "ufw status", "crontab -e", "tail -f /var/log/syslog",
    ]
}

extension String {
    fileprivate var trimmed: String {
        guard let first = firstIndex(where: { !$0.isWhitespace }), let last = lastIndex(where: { !$0.isWhitespace }) else { return "" }
        return String(self[first...last])
    }
}
