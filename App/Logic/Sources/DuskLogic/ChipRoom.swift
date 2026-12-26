/// How the suggestions share the width above the keys, and how high the row for them is.
public enum ChipRoom {
    /// Each one as wide as its text, as long as all fit. Otherwise only the long ones give way.
    public static func widths(_ wanted: [Double], room: Double, gap: Double) -> [Double] {
        var left = room - gap * Double(max(wanted.count - 1, 0))
        guard wanted.reduce(0, +) > left else { return wanted }
        var result = wanted
        var open = Array(wanted.indices)
        while !open.isEmpty {
            let share = left / Double(open.count)
            let small = open.filter { wanted[$0] <= share }
            guard !small.isEmpty else {
                for index in open { result[index] = max(share, 0) }
                break
            }
            left -= small.map { wanted[$0] }.reduce(0, +)
            open.removeAll(where: small.contains)
        }
        return result
    }

    /// Whole rows of text, so that no letter is cut when the text makes room. Together with `rest`, the piece of a row
    /// that is left over anyway, high enough for a finger.
    public static func rows(cell: Double, rest: Double = 0, atLeast height: Double = 29) -> Int {
        guard cell > 0 else { return 2 }
        return max(1, Int(((height - rest) / cell).rounded(.up)))
    }

    /// How many rows the text is moved up. `below`: rows under the cursor that it could use. Once moved it stays, so that
    /// nothing jumps while the suggestions come and go, until there is plenty of room again.
    public static func lift(now: Int, rows: Int, below: Int, above: Int, hasChips: Bool) -> Int {
        // The line that is typed may not leave at the top either.
        guard above >= rows else { return 0 }
        if below < rows { return hasChips || now > 0 ? rows : 0 }
        return now > 0 && below < rows + 3 ? rows : 0
    }
}
