/// The line in which one types, as in bash: moving, deleting, history, and lines longer than the screen.
struct LineEditor {
    private(set) var letters: [Character] = []
    private(set) var cursor = 0
    var prompt = ""
    /// Cells that the prompt takes, without its colours.
    var promptWidth = 0
    var columns = 80

    private(set) var history: [String] = []
    private var historyIndex = 0
    private var unfinished = ""
    private var cut: [Character] = []

    var text: String { String(letters) }

    mutating func clear() {
        letters = []
        cursor = 0
        historyIndex = history.count
        unfinished = ""
    }

    mutating func remember(_ line: String) {
        if !line.isEmpty, history.last != line { history.append(line) }
        if history.count > 500 { history.removeFirst(history.count - 500) }
        historyIndex = history.count
    }

    // MARK: Changing. Each returns what has to be written to the screen.

    mutating func insert(_ new: String) -> String {
        let added = Array(new)
        guard !added.isEmpty else { return "" }
        let atEnd = cursor == letters.count
        let before = position(cursor)
        letters.insert(contentsOf: added, at: cursor)
        cursor += added.count
        // Letters may join (a letter and an accent that came later), so read them again.
        let joined = Array(String(letters))
        if joined.count != letters.count {
            cursor = max(0, cursor - (letters.count - joined.count))
            letters = joined
            return redraw(cursorWas: before)
        }
        let after = position(cursor)
        if atEnd, after.row == before.row, !after.atEdge { return new }
        return redraw(cursorWas: before)
    }

    mutating func perform(_ key: PracticeKey) -> String {
        let before = position(cursor)
        switch key {
        case .backspace, .control("h"):
            guard cursor > 0 else { return "\u{7}" }
            cursor -= 1
            letters.remove(at: cursor)
        case .delete, .control("d"):
            guard cursor < letters.count else { return "\u{7}" }
            letters.remove(at: cursor)
        case .left, .control("b"):
            guard cursor > 0 else { return "\u{7}" }
            cursor -= 1
        case .right, .control("f"):
            guard cursor < letters.count else { return "\u{7}" }
            cursor += 1
        case .home, .control("a"): cursor = 0
        case .end, .control("e"): cursor = letters.count
        case .wordLeft: cursor = wordStart
        case .wordRight: cursor = wordEnd
        case .deleteWordLeft, .control("w"): remove(wordStart..<cursor)
        case .deleteWordRight: remove(cursor..<wordEnd)
        case .control("u"): remove(0..<cursor)
        case .control("k"): remove(cursor..<letters.count)
        case .control("y"): return insert(String(cut))
        case .up, .control("p"):
            guard historyIndex > 0 else { return "\u{7}" }
            if historyIndex == history.count { unfinished = text }
            historyIndex -= 1
            replace(with: history[historyIndex])
        case .down, .control("n"):
            guard historyIndex < history.count else { return "\u{7}" }
            historyIndex += 1
            replace(with: historyIndex == history.count ? unfinished : history[historyIndex])
        default: return ""
        }
        return redraw(cursorWas: before)
    }

    private mutating func replace(with line: String) {
        letters = Array(line)
        cursor = letters.count
    }

    private mutating func remove(_ range: Range<Int>) {
        guard !range.isEmpty else { return }
        cut = Array(letters[range])
        letters.removeSubrange(range)
        cursor = range.lowerBound
    }

    private var wordStart: Int {
        var index = cursor
        while index > 0, letters[index - 1] == " " { index -= 1 }
        while index > 0, letters[index - 1] != " " { index -= 1 }
        return index
    }

    private var wordEnd: Int {
        var index = cursor
        while index < letters.count, letters[index] == " " { index += 1 }
        while index < letters.count, letters[index] != " " { index += 1 }
        return index
    }

    // MARK: Drawing

    private struct Position {
        var row = 0
        var column = 0
        /// The last cell of a row is filled; a terminal then waits with the line break.
        var atEdge = false
    }

    private func position(_ count: Int) -> Position {
        var place = Position()
        func advance(_ width: Int) {
            guard width > 0 else { return }
            if place.column + width > columns {
                place.row += 1
                place.column = 0
            }
            place.column += width
        }
        for _ in 0..<promptWidth { advance(1) }
        for letter in letters.prefix(count) { advance(TextWidth.of(letter)) }
        if place.column >= columns {
            place.row += 1
            place.column = 0
            place.atEdge = true
        }
        return place
    }

    /// The prompt and the line, for a cursor that stands at the beginning of an empty row.
    func drawing() -> String {
        var out = prompt + text
        let end = position(letters.count)
        if end.atEdge { out += " \r\u{1B}[K" }  // makes the terminal go to the next row now
        let target = position(cursor)
        if end.row > target.row { out += "\u{1B}[\(end.row - target.row)A" }
        if cursor < letters.count || end.row > target.row {
            out += "\r"
            if target.column > 0 { out += "\u{1B}[\(target.column)C" }
        }
        return out
    }

    private func redraw(cursorWas: Position) -> String {
        var out = "\r"
        if cursorWas.row > 0 { out += "\u{1B}[\(cursorWas.row)A" }
        return out + "\u{1B}[J" + drawing()
    }

    /// Goes below the line, before output is written.
    func leave() -> String {
        let end = position(letters.count)
        let down = end.row - position(cursor).row
        return (down > 0 ? "\u{1B}[\(down)B" : "") + (end.atEdge ? "\r" : "\r\n")
    }
}
