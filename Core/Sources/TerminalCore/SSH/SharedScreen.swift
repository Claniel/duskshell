/// Which program has our terminal on the server.
public enum Surroundings: Sendable, Equatable {
    /// The shell, or a program that has the terminal for itself.
    case nothingShared
    case screen(SharedScreen)
    case tmux
    /// `ssh`, `docker` and the like have the terminal. What runs behind them cannot be seen from here.
    case hidden
    /// The server does not let us look.
    case unknown
}

/// Our place in a session of GNU `screen`, in which others may be too.
///
/// `screen` keeps the size of the one that was there first. When somebody joins with a small phone, or their keyboard
/// comes up, it does nothing. Its command `fit` changes that, for the terminal in which it is given. From outside
/// `screen -X` gives it to the terminal that came last, whoever that is, so `at pts/3% fit` names ours.
public struct SharedScreen: Sendable, Equatable {
    /// The process through which we are in the session. It ends when we leave.
    let client: Int
    /// The name of the terminal without `/dev/`, as `screen` knows it: `pts/3`.
    let terminal: String
    /// Whose session it is, if not our own. Only set if we may tell it something nevertheless.
    let user: Int?
    /// What stands behind `screen` in the command.
    let words: [String]
    /// Not a session of somebody else.
    let canBeTold: Bool
    /// There is another terminal in a `screen` whose name begins like ours. `at pts/3%` also means `pts/30`.
    var hasNeighbour = false
    /// The number of the session, once it is known for sure.
    var session: Int?

    /// Whether we have been in it all the time since then.
    public func isSame(as other: SharedScreen?) -> Bool { client == other?.client && terminal == other?.terminal }
}

public enum FitAnswer: Sendable, Equatable {
    /// The session has the size of our terminal.
    case fits(SharedScreen)
    /// We are not in it any more.
    case left
    /// It does not listen.
    case cannot
}

// MARK: Looking

extension Surroundings {
    private static let sign = "=duskshell-place"

    /// All processes that have a terminal, one in each line. On Linux from `/proc`, which is always there, elsewhere from
    /// `ps`. The arguments are only read of `screen`: others may have a password in them.
    static let question: String = {
        let linux = [
            "for f in /proc/[0-9]*; do { read -r l < \"$f/stat\"; } 2>/dev/null || continue",
            "c=${l#*\"(\"}; c=${c%\")\"*}; set -- ${l##*\") \"}",
            "case \"$5\" in 0|\"\") continue;; esac",
            "a=; u=-",
            "case \"$c\" in screen*) a=$(tr \"\\000\" \" \" < \"$f/cmdline\" 2>/dev/null); "
                + "while read -r k v r; do case \"$k\" in Uid:) u=$v; break;; esac; done < \"$f/status\";; esac",
            "echo \"${l%% *} $2 $3 $5 $6 $u $c $a\"; done",
        ].joined(separator: "; ")
        let others = "ps -a -o pid= -o ppid= -o pgid= -o tty= -o tpgid= -o ruid= -o ucomm= -o args= | "
            + "while read -r p q g t f u c a; do case \"$c\" in *creen*) ;; *) a=;; esac; echo \"$p $q $g $t $f $u $c $a\"; done"
        return ServerScript.inShell(
            "echo \"\(sign) $PPID $(id -u)\"; if [ -r /proc/self/stat ]; then \(linux); else \(others); fi")
    }()

    private struct Process {
        let number: Int, parent: Int, group: Int
        let terminal: String
        /// The group of processes that the keyboard belongs to.
        let front: Int
        let user: Int?
        /// The name of the program, and its arguments if they were read.
        let name: String
        let words: [String]

        init?(_ line: String) {
            let parts = line.split(separator: " ", maxSplits: 6).map(String.init)
            guard parts.count == 7, let number = Int(parts[0]), let parent = Int(parts[1]), let group = Int(parts[2]), let front = Int(parts[4]),
                let terminal = Self.terminal(parts[3])
            else { return nil }
            (self.number, self.parent, self.group, self.front, self.terminal) = (number, parent, group, front, terminal)
            user = Int(parts[5])
            // tmux calls itself `tmux: client`.
            let words = parts[6].split(separator: " ").map(String.init)
            name = (words.first ?? "").lowercased().filter { $0 != ":" }
            self.words = Array(words.dropFirst())
        }

        /// Linux tells the number of the device, `ps` the name.
        private static func terminal(_ text: String) -> String? {
            guard let number = Int(text) else {
                let isName = text.first?.isLetter == true && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "/") }
                return isName ? text : nil
            }
            guard let device = UInt32(exactly: number) else { return nil }
            let major = Int(device >> 8 & 0xFFF), minor = Int(device & 0xFF | device >> 12 & 0xFFF00)
            guard (136...143).contains(major) else { return nil }
            return "pts/\((major - 136) * 256 + minor)"
        }

        var isInFront: Bool { group == front }
    }

    /// Goes from the shell of our terminal down to what runs in it. `pane`: tmux has our terminal and shows this one.
    static func read(_ output: [UInt8], pane: String? = nil) -> Surroundings {
        guard let answer = ServerScript.answer(output, after: sign) else { return .unknown }
        let numbers = answer.first.split(separator: " ").compactMap { Int($0) }
        guard numbers.count == 2 else { return .unknown }
        let (parent, me) = (numbers[0], numbers[1])
        let all = answer.lines.compactMap(Process.init)
        // The terminal and this question are children of the same `sshd`.
        guard let shell = all.first(where: { pane == nil ? $0.parent == parent : $0.terminal == pane }) else { return .unknown }

        var ours = [shell]
        var index = 0
        while index < ours.count, ours.count < 500 {
            let known = Set(ours.map(\.number))
            // The other half of `screen` and `tmux`, with the shells in it, has no terminal and is not in the list.
            ours += all.filter { $0.parent == ours[index].number && !known.contains($0.number) }
            index += 1
        }
        let front = ours.filter(\.isInFront)
        if let screen = front.last(where: { $0.name == "screen" }) {
            let isOurs = screen.user == me || screen.user == nil
            let hasNeighbour = all.contains {
                $0.name == "screen" && $0.user == screen.user && $0.terminal != screen.terminal && $0.terminal.hasPrefix(screen.terminal)
            }
            var words = screen.words
            if words.first?.lowercased().hasSuffix("screen") == true { words.removeFirst() }
            return .screen(
                SharedScreen(
                    client: screen.number, terminal: screen.terminal, user: isOurs ? nil : screen.user, words: words,
                    canBeTold: isOurs || me == 0, hasNeighbour: hasNeighbour))
        }
        if pane != nil || front.contains(where: { $0.name == "tmux" }) { return .tmux }
        return front.contains { hiding.contains($0.name) } ? .hidden : .nothingShared
    }

    private static let hiding: Set<String> = [
        "ssh", "autossh", "dbclient", "mosh-client", "telnet", "docker", "podman", "kubectl", "lxc", "lxc-attach", "incus", "machinectl",
    ]
}

/// Somebody may use `screen` inside of tmux, for example with "Keep my work running". tmux itself follows our size, but
/// the `screen` in it does not.
enum TmuxPane {
    private static let sign = "=duskshell-pane"

    static let question = ServerScript.inShell(
        ServerScript.path + "echo \"\(sign)\"; tmux list-clients -F \"#{client_tty} #{pane_tty}\" 2>/dev/null")

    /// The terminal of the pane that is shown on ours. Which one ours is, stands in the list of processes.
    static func read(_ output: [UInt8], client: String) -> String? {
        guard let lines = ServerScript.answer(output, after: sign)?.lines else { return nil }
        for line in lines {
            let words = line.split(separator: " ").map { $0.hasPrefix("/dev/") ? String($0.dropFirst(5)) : String($0) }
            if words.count >= 2, words[0] == client, words[1].first?.isLetter == true { return words[1] }
        }
        return nil
    }
}

extension Surroundings {
    /// The terminal on which our tmux is, if there is one.
    static func tmuxTerminal(_ output: [UInt8]) -> String? {
        guard let answer = ServerScript.answer(output, after: sign), let parent = answer.first.split(separator: " ").first.flatMap({ Int($0) })
        else { return nil }
        let all = answer.lines.compactMap(Process.init)
        guard let shell = all.first(where: { $0.parent == parent }) else { return nil }
        return all.first { $0.name == "tmux" && $0.terminal == shell.terminal && $0.isInFront }?.terminal
    }
}

// MARK: Fitting

extension SharedScreen {
    private static let sign = "=duskshell-fit"

    /// The place for its sockets, if the person has chosen another one.
    private static func sockets(of process: Int) -> String {
        "e=$(tr \"\\000\" \"\\n\" < /proc/\(process)/environ 2>/dev/null | sed -n \"s/^SCREENDIR=//p\"); "
            + "if [ -n \"$e\" ]; then SCREENDIR=$e; export SCREENDIR; fi; "
    }

    /// Tells the session to take the size of our terminal, and no other. A session in which our terminal is not does
    /// nothing and says nothing, so if it is not clear which one is ours, all are told. If a neighbour with a similar name
    /// is in the same session, or may be, it stays as it is: otherwise the session could take the size of the neighbour.
    ///
    /// `@` keeps `screen` from writing "command from ..." across our last row. Before 4.1 it did not know that.
    var fitCommand: String {
        let numbers = "sed -n \"s/^[[:space:]]\\{1,\\}\\([0-9]\\{1,\\}\\.[^[:space:]]*\\).*ttached).*$/\\1/p\""
        return ServerScript.inShell(
            ServerScript.path + "d=\"\(terminal)\"; if kill -0 \(client) 2>/dev/null; then :; else echo \"\(Self.sign) left\"; exit 0; fi; "
                + Self.sockets(of: client)
                + "q=@; case \"$(screen --version 2>/dev/null)\" in *\" 4.00\"*|*\" 3.\"*) q=;; \"\") echo \"\(Self.sign) none\"; exit 0;; esac; "
                + "m=; n=; w=\(hasNeighbour ? "1" : ""); for s in $(screen -ls 2>/dev/null | \(numbers)); do n=\"$n $s\"; "
                + "l=$(ls -l \"/proc/${s%%.*}/fd\" 2>/dev/null); if echo \"$l\" | grep -q \"/dev/$d\\$\"; then m=$s; w=; "
                + "if echo \"$l\" | grep -q \"/dev/$d[0-9]\"; then w=1; fi; fi; done; "
                + "if [ -n \"$w\" ]; then echo \"\(Self.sign) crowded\"; exit 0; fi; "
                + "for s in ${m:-$n}; do screen -S \"${s%%.*}.\" -X \"${q}at\" \"$d%\" fit; done; "
                + "echo \"\(Self.sign) told $m\"; for s in $n; do echo \"$s\"; done",
            as: user)
    }

    func read(_ output: [UInt8]) -> FitAnswer {
        guard let answer = ServerScript.answer(output, after: Self.sign) else { return .cannot }
        let words = answer.first.split(separator: " ").map(String.init)
        guard words.first == "told" else { return words.first == "left" ? .left : .cannot }
        let all = answer.lines.filter { !$0.isEmpty }
        guard !all.isEmpty else { return .cannot }
        var result = self
        result.session = (words.dropFirst().first ?? Self.ours(all, words: self.words)).flatMap(Self.number)
        return .fits(result)
    }

    private static func number(_ name: String) -> Int? { Int(name.prefix { $0 != "." }) }

    /// Which one it is, if the server does not let us look into it: the only one, or the one that was named.
    private static func ours(_ all: [String], words: [String]) -> String? {
        if all.count == 1 { return all[0] }
        let named = all.filter { whole in
            let name = whole.drop { $0 != "." }.dropFirst()
            return words.contains { !$0.hasPrefix("-") && (whole.hasPrefix($0) || name.hasPrefix($0)) }
        }
        return named.count == 1 ? named[0] : nil
    }

    /// Gives the others their size back when we have left: the one who came last decides. It waits a little until our
    /// terminal is really out, at most ten seconds, and does that by itself, because our connection may end meanwhile.
    var giveBackCommand: String? {
        guard let session else { return nil }
        return ServerScript.inShell(
            ServerScript.path + Self.sockets(of: session)
                + "( i=0; while kill -0 \(client) 2>/dev/null; do i=$((i+1)); if [ $i -gt 10 ]; then exit; fi; sleep 1; done; "
                + "if screen -ls 2>/dev/null | grep -q \"^[[:space:]]*\(session)\\..*ttached)\"; then screen -S \"\(session).\" -X fit; fi "
                + ") </dev/null >/dev/null 2>&1 &",
            as: user)
    }
}
