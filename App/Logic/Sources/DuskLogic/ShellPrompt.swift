/// Tells the prompt of a shell from everything else that may stand before the cursor.
///
/// Only behind such a prompt the app follows what is typed, so nothing that is typed at the question for a password, in
/// an editor or in the console of a database is ever looked at.
public enum ShellPrompt {
    /// `line`: the row with the cursor, up to the cursor.
    public static func isOne(_ line: String) -> Bool {
        var text = Substring(line)
        while text.last?.isWhitespace == true { text.removeLast() }
        while text.first?.isWhitespace == true { text.removeFirst() }
        guard let last = text.last, text.count <= 200, !PasswordQuestion.isAsked(in: line) else { return false }
        let before = text.dropLast().last
        switch last {
        case ">":
            // `me@web ~>` and `PS /home>`, but not `mysql>`, `>>>` or the `>` of a line that goes on.
            return text.contains { "@~/\\".contains($0) }
        case "#":
            // `root@web:~#`, but not `mydb=#`.
            return !(before.map { "=-('\"".contains($0) } ?? false)
        case "%":
            // `me@web ~ %` and `web1%`, but not `100%`.
            let word = text.dropLast().split(separator: " ").last ?? ""
            return word.isEmpty || text.dropLast().last == " " || !word.allSatisfy { $0.isNumber || $0 == "." || $0 == "," }
        default:
            // Some themes put their sign at the beginning: `➜  ~ git:(main)`.
            return signs.contains(last) || text.first.map { firstSigns.contains($0) } == true
        }
    }

    private static let signs: Set<Character> = [
        "$", "❯", "➜", "→", "»", "λ", "▶", "⟩", "›", "⇒", "✗", "✘", "✔", "➤", "➔", "❱", "⟫", "ᐅ", "\u{E0B0}", "\u{E0B4}", "\u{E0B8}", "\u{E0BC}",
    ]
    private static let firstSigns: Set<Character> = ["➜", "❯", "λ"]
}
