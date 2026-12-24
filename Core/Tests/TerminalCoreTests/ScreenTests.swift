import Testing

@testable import TerminalCore

/// A terminal with only as much as the practice server uses. It wraps like xterm: the last cell of a row is filled,
/// and only the next letter goes to the next row.
struct Screen {
    let columns: Int
    var rows: [[Character]] = [[]]
    var row = 0
    var column = 0
    var waits = false

    init(columns: Int) { self.columns = columns }

    mutating func write(_ text: String) {
        var scalars = Array(text)[...]
        while let letter = scalars.popFirst() {
            switch letter {
            case "\r\n":
                (column, waits) = (0, false)
                down()
            case "\r": (column, waits) = (0, false)
            case "\n":
                waits = false
                down()
            case "\u{7}": break
            case "\u{1B}":
                guard scalars.popFirst() == "[" else { continue }
                var number = ""
                while let next = scalars.popFirst() {
                    if next.isNumber || next == ";" || next == "?" { number.append(next) } else {
                        command(next, Int(number) ?? 0)
                        break
                    }
                }
            default: put(letter)
            }
        }
    }

    private mutating func down() {
        row += 1
        while rows.count <= row { rows.append([]) }
    }

    private mutating func put(_ letter: Character) {
        let width = TextWidth.of(letter)
        if waits || column + width > columns {
            column = 0
            waits = false
            down()
        }
        while rows[row].count < column + width { rows[row].append(" ") }
        rows[row][column] = letter
        if width == 2 { rows[row][column + 1] = "\u{0}" }
        column += width
        if column >= columns { (column, waits) = (columns - 1, true) }
    }

    private mutating func command(_ name: Character, _ number: Int) {
        let count = max(number, 1)
        if name != "m" { waits = false }
        switch name {
        case "A": row = max(0, row - count)
        case "B": row = min(rows.count - 1, row + count)
        case "C": column = min(columns - 1, column + count)
        case "H": (row, column) = (0, 0)
        case "J":
            if number == 0 {
                rows[row] = Array(rows[row].prefix(column))
                rows.removeLast(rows.count - row - 1)
            } else if number == 2 { rows = Array(repeating: [], count: rows.count) }
        case "K": rows[row] = Array(rows[row].prefix(column))
        default: break
        }
    }

    /// Without empty rows at the end.
    var text: String {
        var text = allRows
        while text.last == "\n" { text.removeLast() }
        return text
    }

    private var allRows: String {
        rows.map { String($0.filter { $0 != "\u{0}" }) }.map { line in
            var line = line
            while line.last == " " { line.removeLast() }
            return line
        }.joined(separator: "\n")
    }
}

@Suite struct LineEditorTests {
    /// Whatever one does in the line, the screen has to show the prompt, the line and the cursor where they belong.
    @Test(arguments: [7, 10, 20, 33, 80]) func screenAlwaysShowsTheLine(columns: Int) {
        let letters = ["a", "b", " ", "я", "щ", "日", "👍", "x"]
        let keys: [PracticeKey] = [
            .backspace, .delete, .left, .right, .home, .end, .wordLeft, .wordRight, .deleteWordLeft, .control("u"),
            .control("k"), .control("y"), .up, .down, .left, .left, .backspace,
        ]
        for _ in 0..<60 {
            var editor = LineEditor()
            editor.columns = columns
            editor.prompt = "\u{1B}[32m~$\u{1B}[0m "
            editor.promptWidth = 3
            editor.remember("one longer line from the past, it does not fit")
            editor.clear()
            var screen = Screen(columns: columns)
            screen.write(editor.drawing())
            for _ in 0..<60 {
                if Int.random(in: 0..<3) > 0 {
                    screen.write(editor.insert((0..<Int.random(in: 1...4)).compactMap { _ in letters.randomElement() }.joined()))
                } else if let key = keys.randomElement() {
                    screen.write(editor.perform(key))
                }
                var expected = Screen(columns: columns)
                expected.write("~$ " + editor.text)
                #expect(screen.text == expected.text)
                var before = Screen(columns: columns)
                before.write("~$ " + String(editor.letters.prefix(editor.cursor)))
                // At the edge the editor has already gone to the next row.
                let place = before.waits ? (before.row + 1, 0) : (before.row, before.column)
                #expect((screen.row, screen.column) == place, "\(editor.text) \(editor.cursor)")
                if screen.text != expected.text { return }
            }
        }
    }

    @Test func outputBeginsBelowTheLine() {
        var editor = LineEditor()
        editor.columns = 10
        var screen = Screen(columns: 10)
        screen.write(editor.insert("0123456789abcde"))
        screen.write(editor.perform(.home))
        screen.write(editor.leave() + "out")
        #expect(screen.text == "0123456789\nabcde\nout")
    }
}
