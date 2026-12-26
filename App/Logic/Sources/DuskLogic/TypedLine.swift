/// The rows of the screen that matter while somebody types.
public struct RowsAtCursor: Sendable, Equatable {
    /// Some rows above the cursor, each one as wide as the terminal. The nearest is last.
    public var above: [String]
    /// The row with the cursor, up to the cursor.
    public var line: String
    /// Nothing stands below. In tmux and in programs that fill the screen the last row does not count.
    public var isFreeBelow: Bool

    public init(above: [String] = [], line: String, isFreeBelow: Bool = true) {
        self.above = above
        self.line = line
        self.isFreeBelow = isFreeBelow
    }
}

/// Follows the line that is typed behind the prompt of a shell, so that the rest of it can be suggested.
///
/// It takes nothing on trust: a line only counts as long as the screen shows exactly the prompt and what was typed. A
/// password is not shown, so it can never be such a line. And it is not even collected: that begins only behind something
/// that looks like the prompt of a shell, and ends at once if the letters do not appear.
public struct TypedLine: Sendable, Equatable {
    private enum State: Sendable, Equatable {
        /// The next letter begins a line, if there is a prompt.
        case waiting
        /// Nothing is followed until the next Return.
        case silent
        case following(prompt: String, text: String)
    }

    private var state = State.waiting
    /// Tab was pressed: the shell may have written more than what was typed.
    private var isOpen = false
    /// The first key of a combination like Ctrl+A D, for screen and tmux.
    private var skipsNext = false
    private var isPasting = false
    /// The screen has shown the whole line.
    public private(set) var agrees = false

    public init() {}

    /// Letters were sent that have not appeared on the screen yet.
    public var waitsForEcho: Bool {
        if case .following = state { return !agrees }
        return false
    }

    /// What was typed behind the prompt so far, also what has not appeared yet. nil: there is nothing to follow.
    public var typed: String? {
        if case .following(_, let text) = state { return text }
        return nil
    }

    /// Something secret is typed now. Nothing of it is taken in, whatever the screen shows.
    public mutating func beSilent() { begin(.silent) }

    /// The letters did not appear. So they were not meant to be seen, and are forgotten.
    public mutating func forget() {
        guard waitsForEcho else { return }
        begin(.silent)
    }

    /// Another program has the terminal now, or a new connection.
    public mutating func beginAgain() { self = TypedLine() }

    // MARK: What is sent

    /// Everything that goes to the server has to come by here. `rows` is only asked when a line begins. Returns a line
    /// that was carried out with Return, if the screen has shown all of it.
    public mutating func sent(_ bytes: [UInt8], rows: () -> RowsAtCursor?) -> String? {
        var done: String?
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 0x1B {
                let sequence = Sequence(bytes[index...])
                index += sequence.length
                switch sequence.kind {
                case .report: break
                case .pasteBegins: isPasting = true
                case .pasteEnds: isPasting = false
                case .key: other()
                }
                continue
            }
            if byte < 0x20 || byte == 0x7F {
                index += 1
                if let line = control(byte) { done = line }
                continue
            }
            var end = index
            while end < bytes.count, bytes[end] >= 0x20, bytes[end] != 0x7F { end += 1 }
            type(String(decoding: bytes[index..<end], as: UTF8.self), rows)
            index = end
        }
        return done
    }

    private mutating func type(_ letters: String, _ rows: () -> RowsAtCursor?) {
        var letters = Substring(letters)
        if skipsNext {
            skipsNext = false
            letters = letters.dropFirst()
        }
        guard !letters.isEmpty else { return }
        agrees = false
        switch state {
        case .silent: return
        case .following(let prompt, let text):
            state = .following(prompt: prompt, text: text + letters)
        case .waiting:
            guard let now = rows(), now.isFreeBelow, ShellPrompt.isOne(now.line) else {
                state = .silent
                return
            }
            state = .following(prompt: now.line, text: String(letters))
        }
        isOpen = false
    }

    private mutating func control(_ byte: UInt8) -> String? {
        let wasPrefix = skipsNext
        skipsNext = false
        switch byte {
        case 0x0D, 0x0A:
            var done: String?
            // Several pasted lines are not one command.
            if !isPasting, agrees, case .following(_, let text) = state { done = text }
            begin(.waiting)
            return done
        case 0x09:
            if case .following = state { (isOpen, agrees) = (true, false) }
        case 0x08, 0x7F:
            guard case .following(let prompt, let text) = state, !text.isEmpty else { return nil }
            (state, agrees, isOpen) = (.following(prompt: prompt, text: String(text.dropLast())), false, false)
        case 0x17:
            guard case .following(let prompt, var text) = state else { return nil }
            while text.last == " " { text.removeLast() }
            while let last = text.last, last != " " { text.removeLast() }
            (state, agrees, isOpen) = (.following(prompt: prompt, text: text), false, false)
        case 0x0C: agrees = false
        case 0x01, 0x02:
            // The first key of screen or tmux. In a shell it only moves the cursor, then the next letter finds no prompt.
            begin(.waiting)
            skipsNext = !wasPrefix
        default:
            // Ctrl+C, Ctrl+U and the like empty the line, others change it in ways that are not worth following.
            begin(.waiting)
        }
        return nil
    }

    /// An arrow and the like: the line may be another one now.
    private mutating func other() {
        skipsNext = false
        if state != .silent { begin(.waiting) }
    }

    private mutating func begin(_ new: State) {
        (state, agrees, isOpen) = (new, false, false)
    }

    // MARK: What the screen shows

    /// The line, if the screen shows the prompt and exactly this behind it.
    public mutating func shown(in rows: RowsAtCursor) -> String? {
        guard case .following(let prompt, let text) = state else { return nil }
        agrees = false
        guard rows.isFreeBelow else { return nil }
        let wanted = prompt + text
        var seen = rows.line
        for step in 0...rows.above.count {
            if step > 0 { seen = rows.above[rows.above.count - step] + seen }
            // fish writes its own suggestion in grey, and with it big letters where small ones were typed.
            if seen == wanted || seen.count == wanted.count && seen.lowercased() == wanted.lowercased() {
                agrees = true
                return text
            }
            if isOpen, seen.hasPrefix(wanted) {
                let longer = String(seen.dropFirst(prompt.count))
                state = .following(prompt: prompt, text: longer)
                agrees = true
                return longer
            }
            if seen.count > wanted.count + 400 { break }
        }
        return nil
    }

    // MARK: Sequences that begin with Escape

    private struct Sequence {
        enum Kind { case key, report, pasteBegins, pasteEnds }
        var kind = Kind.key
        var length = 1

        init(_ bytes: ArraySlice<UInt8>) {
            let all = Array(bytes.prefix(4096))
            guard all.count > 1 else { return }
            switch all[1] {
            case UInt8(ascii: "["):
                if all.count > 2, all[2] == UInt8(ascii: "M") {
                    // The old way to tell where the mouse is: three bytes more.
                    (kind, length) = (.report, min(6, all.count))
                    return
                }
                let end = all[2...].firstIndex { (0x40...0x7E).contains($0) } ?? all.count - 1
                length = end + 1
                let inside = String(decoding: all[2...end], as: UTF8.self)
                switch inside {
                case "200~": kind = .pasteBegins
                case "201~": kind = .pasteEnds
                // The answers of the terminal itself: where the cursor or the mouse is, what kind of terminal this is.
                case "I", "O": kind = .report
                default:
                    if inside.first.map({ "?><=".contains($0) }) == true { kind = .report }
                    if inside.hasSuffix("R"), inside.contains(";") { kind = .report }
                    if inside.hasSuffix("n") || inside.hasSuffix("t") || inside.hasSuffix("y") { kind = .report }
                }
            case UInt8(ascii: "P"), UInt8(ascii: "]"), UInt8(ascii: "_"), UInt8(ascii: "^"):
                kind = .report
                var index = 2
                while index < all.count {
                    if all[index] == 0x07 { break }
                    if all[index] == 0x1B, index + 1 < all.count, all[index + 1] == UInt8(ascii: "\\") {
                        index += 1
                        break
                    }
                    index += 1
                }
                length = min(index + 1, all.count)
            case UInt8(ascii: "O"): length = min(3, all.count)
            default: length = 2
            }
        }
    }
}
