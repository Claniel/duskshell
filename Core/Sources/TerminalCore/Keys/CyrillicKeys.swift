/// Which Latin letter is meant when somebody holds `ctrl` or `alt` and types a Cyrillic one.
///
/// One table for both Bulgarian layouts (BDS and phonetic). First the letter that sounds or looks the same: `с` is `c`,
/// because Ctrl+C is what people need, wherever the key stands. What has no such letter takes the place
/// that it has on one of the phonetic layouts.
///
/// Ctrl+S has no letter on purpose. It freezes the terminal, and nobody should get there by accident.
public enum CyrillicKeys {
    private static let table: [Character: Character] = [
        "а": "a", "б": "b", "ц": "c", "с": "c", "д": "d", "е": "e", "ф": "f", "г": "g", "х": "h", "и": "i", "й": "j",
        "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "ч": "q", "я": "q", "р": "r", "т": "t", "у": "u",
        "в": "v", "ш": "w", "ж": "x", "ь": "x", "ъ": "y", "з": "z", "ѝ": "i",
        // Neighbours
        "ы": "y", "э": "e", "ё": "e", "і": "i", "ј": "j",
    ]

    /// nil if it is no Cyrillic letter, or one without a partner (`щ`, `ю`). Capital letters stay capital.
    public static func latin(_ character: Character) -> Character? {
        if let latin = table[character] { return latin }
        guard let small = character.lowercased().first, small != character, let latin = table[small] else { return nil }
        return latin.uppercased().first
    }
}
