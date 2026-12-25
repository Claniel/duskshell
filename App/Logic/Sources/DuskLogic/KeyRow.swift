/// A key that the iPhone keyboard lacks.
public enum KeyID: String, Sendable, CaseIterable, Codable, Hashable {
    case esc, tab, ctrl, alt
    case up, down, left, right
    case pipe, slash, minus, tilde
    case controlC, backTab
    case controlD, controlZ, controlR, controlL, controlA, controlE, controlW, controlU, controlK
    case controlX, controlS, controlG, controlN, controlP, controlO, controlB, controlF, controlV, controlY
    /// Not a key of any keyboard: what lies on the clipboard. iOS draws it, so that nobody has to be asked.
    case paste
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
        case paste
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
        case .controlX: return .control("x")
        case .controlS: return .control("s")
        case .controlG: return .control("g")
        case .controlN: return .control("n")
        case .controlP: return .control("p")
        case .controlO: return .control("o")
        case .controlB: return .control("b")
        case .controlF: return .control("f")
        case .controlV: return .control("v")
        case .controlY: return .control("y")
        case .paste: return .paste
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
        case .paste: return "paste"
        case .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12: return rawValue.uppercased()
        default:
            if case .control(let letter) = kind { return "^" + letter.uppercased() }
            return rawValue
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
        .esc, .tab, .ctrl, .alt, .slash, .pipe, .tilde, .minus, .controlC,
        .paste, .up, .down, .left, .right, .controlD, .controlZ, .controlR, .backTab, .dollar, .ampersand, .asterisk, .underscore, .equals,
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

/// The panel with all keys: groups of four, two of them side by side on an upright phone, four on a wide screen.
public enum KeyPanel {
    public static let groups: [[KeyID]] = [
        [.esc, .tab, .ctrl, .alt], [.slash, .pipe, .tilde, .minus],
        [.controlC, .controlD, .controlZ, .controlR], [.left, .up, .down, .right],
        [.home, .pageUp, .pageDown, .end], [.backTab, .paste, .backspace, .enter],
        [.controlL, .controlA, .controlE, .controlW], [.braceOpen, .braceClose, .bracketOpen, .bracketClose],
        [.controlU, .controlK, .controlX, .controlS], [.less, .greater, .parenOpen, .parenClose],
        [.controlG, .controlN, .controlP, .controlO], [.dollar, .ampersand, .asterisk, .semicolon],
        [.f1, .f2, .f3, .f4], [.f5, .f6, .f7, .f8],
        [.f9, .f10, .f11, .f12], [.colon, .question, .exclamation, .equals],
        [.controlB, .controlF, .controlY, .controlV], [.quote, .doubleQuote, .backquote, .backslash],
        [.insert, .delete, .percent, .caret], [.underscore, .plus, .hash, .at],
    ]

    public static func groupsInARow(width: Double) -> Int { width > 560 ? 4 : 2 }

    /// The groups, row by row.
    public static func rows(width: Double) -> [[[KeyID]]] {
        let count = groupsInARow(width: width)
        return stride(from: 0, to: groups.count, by: count).map { Array(groups[$0..<min($0 + count, groups.count)]) }
    }
}
