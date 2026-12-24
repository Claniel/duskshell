/// What happens with text from the clipboard before a server gets it.
public enum Pasting {
    /// Several lines would be carried out at once by a shell that cannot tell pasted text from typed text.
    public static func mustAsk(_ text: String, bracketed: Bool) -> Bool {
        guard !bracketed else { return false }
        return lines(in: text) > 1 || text.contains { $0.isNewline }
    }

    public static func lines(in text: String) -> Int {
        var count = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
        if text.last?.isNewline == true { count -= 1 }
        return max(count, 1)
    }

    /// The bytes to send. Return is what the Return key sends. An escape character inside the text could end the
    /// brackets early and smuggle in a command, so control characters are left out.
    public static func bytes(for text: String, bracketed: Bool) -> [UInt8] {
        var clean = ""
        clean.reserveCapacity(text.count)
        for character in text {
            if character.isNewline {
                clean.append("\r")
            } else if character == "\t" {
                clean.append("\t")
            } else if let value = character.unicodeScalars.first?.value, value < 0x20 || (0x7F...0x9F).contains(value) {
                continue
            } else {
                clean.append(character)
            }
        }
        let body = Array(clean.utf8)
        guard bracketed else { return body }
        return Array("\u{1B}[200~".utf8) + body + Array("\u{1B}[201~".utf8)
    }
}
