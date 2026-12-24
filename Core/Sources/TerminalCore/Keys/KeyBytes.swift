/// Keys that are not letters.
public enum SpecialKey: Sendable, Hashable, CaseIterable {
    case escape, tab, enter, backspace
    case up, down, right, left, home, end
    case insert, delete, pageUp, pageDown
    case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12
}

public struct KeyModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let shift = KeyModifiers(rawValue: 1)
    public static let alt = KeyModifiers(rawValue: 2)
    public static let control = KeyModifiers(rawValue: 4)
}

/// The bytes that a key sends, as xterm sends them. The tests compare with a recording of a real xterm.
public enum KeyBytes {
    /// - Parameter applicationCursor: the program switched it on with `ESC [ ? 1 h` (vim, less, htop). The terminal view
    ///   knows it. Without it the arrows do nothing in some programs.
    public static func special(
        _ key: SpecialKey, _ modifiers: KeyModifiers = [], applicationCursor: Bool = false
    ) -> [UInt8] {
        switch key {
        case .escape: return withAlt(modifiers, [0x1B])
        case .enter: return withAlt(modifiers, [0x0D])
        case .backspace: return withAlt(modifiers, modifiers.contains(.control) ? [0x08] : [0x7F])
        case .tab:
            if modifiers.contains(.shift) { return [0x1B, 0x5B, 0x5A] }
            return withAlt(modifiers, [0x09])
        case .up: return letter("A", modifiers, applicationCursor)
        case .down: return letter("B", modifiers, applicationCursor)
        case .right: return letter("C", modifiers, applicationCursor)
        case .left: return letter("D", modifiers, applicationCursor)
        case .home: return letter("H", modifiers, applicationCursor)
        case .end: return letter("F", modifiers, applicationCursor)
        case .f1: return letter("P", modifiers, true)
        case .f2: return letter("Q", modifiers, true)
        case .f3: return letter("R", modifiers, true)
        case .f4: return letter("S", modifiers, true)
        case .insert: return number(2, modifiers)
        case .delete: return number(3, modifiers)
        case .pageUp: return number(5, modifiers)
        case .pageDown: return number(6, modifiers)
        case .f5: return number(15, modifiers)
        case .f6: return number(17, modifiers)
        case .f7: return number(18, modifiers)
        case .f8: return number(19, modifiers)
        case .f9: return number(20, modifiers)
        case .f10: return number(21, modifiers)
        case .f11: return number(23, modifiers)
        case .f12: return number(24, modifiers)
        }
    }

    /// Typed text while `ctrl` or `alt` is held, for example from the keyboard of the phone.
    ///
    /// Only the first letter gets the modifiers, that is how the keys on the screen behave. A letter for which
    /// `ctrl` means nothing gives nothing, so that one does not type it by mistake.
    public static func text(_ text: String, _ modifiers: KeyModifiers = []) -> [UInt8] {
        let relevant = modifiers.intersection([.control, .alt])
        guard !relevant.isEmpty, let first = text.first else { return Array(text.utf8) }
        let rest = Array(text.dropFirst().utf8)
        // A line break of the keyboard is the key Enter.
        if first == "\n" || first == "\r" { return special(.enter, relevant) + rest }
        if relevant.contains(.control) {
            guard let byte = control(first) else { return rest }
            return withAlt(relevant, [byte]) + rest
        }
        return withAlt(relevant, Array(String(CyrillicKeys.latin(first) ?? first).utf8)) + rest
    }

    /// What `ctrl` and this letter give: `c` and `с` 0x03, `[` Esc, the space 0x00.
    public static func control(_ character: Character) -> UInt8? {
        let latin = CyrillicKeys.latin(character) ?? character
        guard let ascii = latin.asciiValue else { return nil }
        switch ascii {
        case 0x40...0x7E: return ascii & 0x1F
        case UInt8(ascii: " "), UInt8(ascii: "2"): return 0
        case UInt8(ascii: "3")...UInt8(ascii: "7"): return ascii - 0x18
        case UInt8(ascii: "8"), UInt8(ascii: "?"): return 0x7F
        case UInt8(ascii: "/"), UInt8(ascii: "-"): return 0x1F
        default: return nil
        }
    }

    private static func withAlt(_ modifiers: KeyModifiers, _ bytes: [UInt8]) -> [UInt8] {
        modifiers.contains(.alt) ? [0x1B] + bytes : bytes
    }

    /// `ESC [ A`, in application mode `ESC O A`, with modifiers always `ESC [ 1 ; 5 A`.
    private static func letter(_ final: Character, _ modifiers: KeyModifiers, _ application: Bool) -> [UInt8] {
        if !modifiers.isEmpty { return Array("\u{1B}[1;\(modifiers.rawValue + 1)\(final)".utf8) }
        return Array("\u{1B}\(application ? "O" : "[")\(final)".utf8)
    }

    /// `ESC [ 5 ~`, with modifiers `ESC [ 5 ; 5 ~`.
    private static func number(_ number: Int, _ modifiers: KeyModifiers) -> [UInt8] {
        Array("\u{1B}[\(number)\(modifiers.isEmpty ? "" : ";\(modifiers.rawValue + 1)")~".utf8)
    }
}
