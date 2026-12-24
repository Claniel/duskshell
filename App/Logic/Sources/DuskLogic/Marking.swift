/// A place in the terminal: a column and a row, counted from the oldest row that is kept.
public struct Spot: Sendable, Equatable, Hashable, Comparable {
    public var column: Int
    public var row: Int

    public init(column: Int, row: Int) {
        self.column = column
        self.row = row
    }

    public static func < (a: Spot, b: Spot) -> Bool { (a.row, a.column) < (b.row, b.column) }
}

/// One row as it stands on the screen. A wide character fills two cells, the second is empty.
public struct ScreenRow: Sendable, Equatable {
    public var cells: [String]
    /// The row goes on from the one above, the line was only too long.
    public var continues: Bool

    public init(cells: [String], continues: Bool = false) {
        self.cells = cells
        self.continues = continues
    }

    func isFilled(_ column: Int) -> Bool {
        guard cells.indices.contains(column) else { return false }
        if cells[column].isEmpty { return column > 0 && cells[column - 1].isWide }
        return !cells[column].allSatisfy { $0 == " " || $0 == "\u{0}" || $0 == "\u{A0}" }
    }
}

extension String {
    var isWide: Bool {
        guard let first = unicodeScalars.first?.value else { return false }
        return first >= 0x1100 && !(0x2000...0x2E7F).contains(first) || unicodeScalars.contains { $0.value == 0xFE0F }
    }
}

/// What is marked: from `first` to `last`, both included.
public struct Marking: Sendable, Equatable {
    public enum Handle: Sendable { case first, last }

    public var first: Spot
    public var last: Spot

    public init(_ a: Spot, _ b: Spot) {
        first = min(a, b)
        last = max(a, b)
    }

    /// One end follows the finger, the other one stays. If they pass each other, they change roles.
    public func moving(_ handle: Handle, to spot: Spot) -> (marking: Marking, handle: Handle) {
        let fixed = handle == .first ? last : first
        let marking = Marking(fixed, spot)
        if spot == fixed { return (marking, handle) }
        return (marking, spot < fixed ? .first : .last)
    }

    /// The word under a finger. Paths, addresses and links count as one word, brackets and quotes around them do not.
    /// Returns nil on empty ground. `top` is the number of `rows[0]`.
    public static func word(at spot: Spot, in rows: [ScreenRow], top: Int) -> Marking? {
        let index = spot.row - top
        guard rows.indices.contains(index), rows[index].isFilled(spot.column) else { return nil }

        func text(_ s: Spot) -> String? {
            let r = s.row - top
            guard rows.indices.contains(r), rows[r].isFilled(s.column) else { return nil }
            let cell = rows[r].cells[s.column]
            return cell.isEmpty ? "" : cell
        }
        func before(_ s: Spot) -> Spot? {
            if s.column > 0 { return Spot(column: s.column - 1, row: s.row) }
            let r = s.row - top
            guard rows.indices.contains(r), rows[r].continues, rows.indices.contains(r - 1) else { return nil }
            return Spot(column: rows[r - 1].cells.count - 1, row: s.row - 1)
        }
        func after(_ s: Spot) -> Spot? {
            let r = s.row - top
            if s.column + 1 < rows[r].cells.count { return Spot(column: s.column + 1, row: s.row) }
            guard rows.indices.contains(r + 1), rows[r + 1].continues else { return nil }
            return Spot(column: 0, row: s.row + 1)
        }
        func belongs(_ s: Spot) -> Bool {
            guard let t = text(s) else { return false }
            guard let c = t.first else { return true }
            return !separators.contains(c)
        }

        guard belongs(spot) else { return Marking(spot, spot) }
        var start = spot, end = spot
        while let s = before(start), belongs(s) { start = s }
        while let s = after(end), belongs(s) { end = s }
        // A full stop or a comma at the end belongs to the sentence, not to the word.
        while end > start, let c = text(end)?.first, trailing.contains(c), end != spot, let s = before(end) { end = s }
        return Marking(start, end)
    }

    private static let separators = Set<Character>(" \t\"'`()[]{}<>|;,│┃║▌▐«»„“”‘’\u{0}")
    private static let trailing = Set<Character>(".:!?")
}
