/// Looks through the output for signs that another program has taken the terminal, or has given it back. They prove
/// nothing. They only say when it is worth asking the server.
public struct ScreenSigns: Sendable {
    public struct Found: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        /// `screen` begins like this, and everything that wants the whole screen for itself.
        public static let began = Found(rawValue: 1)
        public static let ended = Found(rawValue: 2)
        /// The arrow keys are the usual ones again. Some shells say that before every command.
        public static let mayHaveEnded = Found(rawValue: 4)
    }

    private static let words: [(String, Found)] = [
        ("[!p", .began), ("[?1049h", .began), ("[?1047h", .began), ("[?47h", .began),
        ("[?1049l", .ended), ("[?1047l", .ended), ("[?47l", .ended), ("[?1l", .mayHaveEnded),
    ]
    private static let signs = words.map { (text: Array($0.0.utf8), means: $0.1) }
    private static let longest = 8

    /// The end of the last piece, if a sign may have been cut there.
    private var rest: [UInt8] = []

    public init() {}

    public mutating func read(_ new: [UInt8]) -> Found {
        let bytes = rest.isEmpty ? new : rest + new
        rest = []
        var found: Found = []
        bytes.withUnsafeBufferPointer { all in
            var index = 0
            while index < all.count {
                guard all[index] == 0x1B else {
                    index += 1
                    continue
                }
                let left = all.count - index - 1
                for sign in Self.signs {
                    let count = min(left, sign.text.count)
                    guard (0..<count).allSatisfy({ all[index + 1 + $0] == sign.text[$0] }) else { continue }
                    if count == sign.text.count {
                        found.insert(sign.means)
                    } else {
                        rest = Array(all[index...].prefix(Self.longest))
                    }
                }
                index += 1
            }
        }
        return found
    }
}
