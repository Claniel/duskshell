import Foundation

/// What a person did, read from the bytes that a terminal sends.
enum PracticeKey: Equatable {
    case text(Character)
    case enter, tab, backspace, delete, escape
    case up, down, left, right, home, end, pageUp, pageDown
    case wordLeft, wordRight, deleteWordLeft, deleteWordRight
    case control(Character)
    case mouseWheelUp, mouseWheelDown
}

/// Bytes may arrive in any pieces, also in the middle of a letter or of an arrow key.
struct InputDecoder {
    private var pending: [UInt8] = []

    mutating func feed(_ bytes: [UInt8]) -> [PracticeKey] {
        pending.append(contentsOf: bytes)
        var keys: [PracticeKey] = []
        var index = 0
        while index < pending.count {
            guard let (key, used) = Self.read(pending[index...]) else { break }
            if let key { keys.append(key) }
            index += used
        }
        pending.removeFirst(index)
        // A lone Esc key looks like the beginning of an arrow. Nothing follows in the same piece, so it is Esc.
        if pending == [0x1B] {
            pending = []
            keys.append(.escape)
        }
        if pending.count > 64 { pending = [] }  // no key is that long
        return keys
    }

    /// The key at the beginning and how many bytes it takes, or nil if more bytes are needed.
    private static func read(_ bytes: ArraySlice<UInt8>) -> (PracticeKey?, Int)? {
        guard let first = bytes.first else { return nil }
        switch first {
        case 0x0D, 0x0A: return (.enter, 1)
        case 0x09: return (.tab, 1)
        case 0x7F, 0x08: return (.backspace, 1)
        case 0x1B: return readEscape(bytes)
        case 0x01...0x1A: return (.control(Character(UnicodeScalar(first + 0x60))), 1)
        case 0x00, 0x1C...0x1F: return (nil, 1)
        case 0x20..<0x80: return (.text(Character(UnicodeScalar(first))), 1)
        default: return readLetter(bytes, first: first)
        }
    }

    private static func readLetter(_ bytes: ArraySlice<UInt8>, first: UInt8) -> (PracticeKey?, Int)? {
        let length: Int
        switch first {
        case 0xC2...0xDF: length = 2
        case 0xE0...0xEF: length = 3
        case 0xF0...0xF4: length = 4
        default: return (nil, 1)
        }
        let rest = bytes.dropFirst().prefix(length - 1)
        if let bad = rest.firstIndex(where: { $0 & 0xC0 != 0x80 }) {
            return (nil, bad - bytes.startIndex)
        }
        guard rest.count == length - 1 else { return nil }
        guard let letter = String(bytes: bytes.prefix(length), encoding: .utf8)?.first else { return (nil, length) }
        return (.text(letter), length)
    }

    private static func readEscape(_ bytes: ArraySlice<UInt8>) -> (PracticeKey?, Int)? {
        let rest = bytes.dropFirst()
        guard let second = rest.first else { return nil }
        switch second {
        case UInt8(ascii: "["), UInt8(ascii: "O"):
            let body = rest.dropFirst()
            guard let endIndex = body.firstIndex(where: { (0x40...0x7E).contains($0) }) else { return nil }
            let used = endIndex - bytes.startIndex + 1
            let parameters = String(decoding: body[..<endIndex], as: UTF8.self)
            return (key(final: body[endIndex], parameters: parameters), used)
        case UInt8(ascii: "b"): return (.wordLeft, 2)
        case UInt8(ascii: "f"): return (.wordRight, 2)
        case UInt8(ascii: "d"): return (.deleteWordRight, 2)
        case 0x7F, 0x08: return (.deleteWordLeft, 2)
        case 0x1B: return (.escape, 1)
        default: return (nil, 2)
        }
    }

    private static func key(final: UInt8, parameters: String) -> PracticeKey? {
        let numbers = parameters.split(separator: ";")
        let withModifier = numbers.count > 1 && (numbers.last.flatMap { Int($0) } ?? 1) > 2
        switch final {
        case UInt8(ascii: "A"): return .up
        case UInt8(ascii: "B"): return .down
        case UInt8(ascii: "C"): return withModifier ? .wordRight : .right
        case UInt8(ascii: "D"): return withModifier ? .wordLeft : .left
        case UInt8(ascii: "H"): return .home
        case UInt8(ascii: "F"): return .end
        case UInt8(ascii: "~"):
            switch numbers.first {
            case "1", "7": return .home
            case "4", "8": return .end
            case "3": return .delete
            case "5": return .pageUp
            case "6": return .pageDown
            default: return nil
            }
        case UInt8(ascii: "M"):
            // SGR mouse: ESC [ < button ; column ; row M
            guard parameters.hasPrefix("<"), let button = numbers.first?.dropFirst() else { return nil }
            if button == "64" { return .mouseWheelUp }
            if button == "65" { return .mouseWheelDown }
            return nil
        default: return nil
        }
    }
}
