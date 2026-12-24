/// A key that the iPhone keyboard lacks.
public enum KeyID: String, Sendable, CaseIterable, Codable, Hashable {
    case esc, tab, ctrl, alt
    case up, down, left, right
    case pipe, slash, minus, tilde
    case controlC, backTab
    case controlD, controlZ, controlR, controlL, controlA, controlE, controlW, controlU, controlK
    case home, end, pageUp, pageDown, insert, delete, backspace, enter
    case underscore, dollar, ampersand, asterisk, equals, plus, hash, at, percent, caret, exclamation, question
    case semicolon, colon, quote, doubleQuote, backquote, backslash
    case less, greater, braceOpen, braceClose, bracketOpen, bracketClose, parenOpen, parenClose
    case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12

    public enum Kind: Sendable, Equatable {
        case modifierControl, modifierAlt
        /// A letter that is sent together with Ctrl.
        case control(Character)
        case text(String)
        /// Arrows, F keys and the like. The bytes depend on the state of the terminal.
        case special
    }

    public var kind: Kind {
        switch self {
        case .ctrl: return .modifierControl
        case .alt: return .modifierAlt
        case .controlC: return .control("c")
        case .controlD: return .control("d")
        case .controlZ: return .control("z")
        case .controlR: return .control("r")
        case .controlL: return .control("l")
        case .controlA: return .control("a")
        case .controlE: return .control("e")
        case .controlW: return .control("w")
        case .controlU: return .control("u")
        case .controlK: return .control("k")
        case .esc, .tab, .up, .down, .left, .right, .backTab, .home, .end, .pageUp, .pageDown, .insert, .delete,
            .backspace, .enter, .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12:
            return .special
        default:
            return .text(label)
        }
    }

    /// What stands on the key.
    public var label: String {
        switch self {
        case .esc: return "esc"
        case .tab: return "tab"
        case .ctrl: return "ctrl"
        case .alt: return "alt"
        case .up: return "↑"
        case .down: return "↓"
        case .left: return "←"
        case .right: return "→"
        case .pipe: return "|"
        case .slash: return "/"
        case .minus: return "-"
        case .tilde: return "~"
        case .controlC: return "^C"
        case .controlD: return "^D"
        case .controlZ: return "^Z"
        case .controlR: return "^R"
        case .controlL: return "^L"
        case .controlA: return "^A"
        case .controlE: return "^E"
        case .controlW: return "^W"
        case .controlU: return "^U"
        case .controlK: return "^K"
        case .backTab: return "⇧tab"
        case .home: return "Home"
        case .end: return "End"
        case .pageUp: return "PgUp"
        case .pageDown: return "PgDn"
        case .insert: return "Ins"
        case .delete: return "Del"
        case .backspace: return "⌫"
        case .enter: return "⏎"
        case .underscore: return "_"
        case .dollar: return "$"
        case .ampersand: return "&"
        case .asterisk: return "*"
        case .equals: return "="
        case .plus: return "+"
        case .hash: return "#"
        case .at: return "@"
        case .percent: return "%"
        case .caret: return "^"
        case .exclamation: return "!"
        case .question: return "?"
        case .semicolon: return ";"
        case .colon: return ":"
        case .quote: return "'"
        case .doubleQuote: return "\""
        case .backquote: return "`"
        case .backslash: return "\\"
        case .less: return "<"
        case .greater: return ">"
        case .braceOpen: return "{"
        case .braceClose: return "}"
        case .bracketOpen: return "["
        case .bracketClose: return "]"
        case .parenOpen: return "("
        case .parenClose: return ")"
        default: return rawValue.uppercased()
        }
    }

    /// Keys that go on while they are held.
    public var repeats: Bool {
        switch self {
        case .up, .down, .left, .right, .backspace, .delete, .pageUp, .pageDown: return true
        default: return false
        }
    }
}

/// The row above the keyboard, as somebody has arranged it.
public struct KeyRow: Sendable, Equatable {
    public static let standard: [KeyID] = [
        .esc, .tab, .ctrl, .alt, .up, .down, .left, .right, .pipe, .slash, .minus, .tilde,
        .controlC, .backTab, .dollar, .ampersand, .asterisk, .underscore, .equals,
        .quote, .doubleQuote, .backquote, .backslash, .less, .greater, .semicolon, .colon,
        .braceOpen, .braceClose, .bracketOpen, .bracketClose, .parenOpen, .parenClose,
        .home, .end, .pageUp, .pageDown, .hash, .at, .percent, .caret, .exclamation, .question, .plus,
    ]

    public private(set) var keys: [KeyID]

    public init(keys: [KeyID] = KeyRow.standard) {
        var seen = Set<KeyID>()
        self.keys = keys.filter { seen.insert($0).inserted }
    }

    /// Reads what `stored` wrote. Unknown names, for example from a newer version, are left out.
    public init(stored: String) {
        let known = stored.split(separator: ",").compactMap { KeyID(rawValue: String($0)) }
        self.init(keys: known.isEmpty ? KeyRow.standard : known)
    }

    public var stored: String { keys.map(\.rawValue).joined(separator: ",") }

    /// What can still be added.
    public var unused: [KeyID] { KeyID.allCases.filter { !keys.contains($0) && $0 != .enter } }

    public mutating func remove(_ key: KeyID) {
        guard keys.count > 1 else { return }
        keys.removeAll { $0 == key }
    }

    public mutating func add(_ key: KeyID) {
        guard !keys.contains(key) else { return }
        keys.append(key)
    }

    public mutating func move(from source: Int, to destination: Int) {
        guard keys.indices.contains(source), destination >= 0, destination <= keys.count else { return }
        let key = keys.remove(at: source)
        keys.insert(key, at: destination > source ? destination - 1 : destination)
    }
}

/// The mini keyboard: which key lies where.
public enum KeyPanel {
    public static let combinations: [KeyID] = [
        .controlC, .controlD, .controlZ, .controlR, .controlL,
        .controlA, .controlE, .controlW, .controlU, .controlK,
    ]
    public static let navigation: [KeyID] = [.home, .end, .pageUp, .pageDown, .insert, .delete]
    public static let symbols: [KeyID] = [
        .braceOpen, .braceClose, .bracketOpen, .bracketClose, .less, .greater, .dollar, .ampersand, .asterisk,
        .semicolon, .colon, .quote, .doubleQuote, .backslash, .backquote, .parenOpen, .parenClose,
        .equals, .plus, .underscore, .hash, .at, .percent, .caret, .exclamation, .question,
    ]
    public static let functions: [KeyID] = [.f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12]
}
