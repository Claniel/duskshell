import Foundation

/// A colour without a screen.
public struct Tone: Sendable, Equatable, Hashable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    public init(_ hex: UInt32) {
        red = UInt8((hex >> 16) & 0xFF)
        green = UInt8((hex >> 8) & 0xFF)
        blue = UInt8(hex & 0xFF)
    }

    private init(red: Double, green: Double, blue: Double) {
        func byte(_ value: Double) -> UInt8 { UInt8(max(0, min(255, value.rounded()))) }
        self.red = byte(red)
        self.green = byte(green)
        self.blue = byte(blue)
    }

    /// Brightness as WCAG defines it.
    public var luminance: Double {
        func linear(_ value: UInt8) -> Double {
            let c = Double(value) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// 1 to 21. Text needs 4.5.
    public func contrast(to other: Tone) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// `share` 0: this colour, 1: the other one.
    public func mixed(with other: Tone, _ share: Double) -> Tone {
        func mix(_ a: UInt8, _ b: UInt8) -> Double { Double(a) + (Double(b) - Double(a)) * share }
        return Tone(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }

    /// This colour, or the nearest one towards white or black that can be read on all of these grounds.
    public func readable(on grounds: [Tone], atLeast wanted: Double = Tone.readable) -> Tone {
        func isEnough(_ tone: Tone) -> Bool { grounds.allSatisfy { tone.contrast(to: $0) >= wanted } }
        if isEnough(self) { return self }
        let white = Tone(0xFFFFFF), black = Tone(0x000000)
        func worst(_ tone: Tone) -> Double { grounds.map { tone.contrast(to: $0) }.min() ?? 21 }
        let goal = worst(white) >= worst(black) ? white : black
        for step in 1...50 {
            let tone = mixed(with: goal, Double(step) / 50)
            if isEnough(tone) { return tone }
        }
        return goal
    }

    /// What WCAG asks of text.
    public static let readable = 4.5
}

/// The colours of the app itself: one quiet night, and what lies on it is only a little lighter. The only place where
/// they stand. DESIGN.md says why they are what they are. The terminal can wear other ones, see `Theme`.
public enum Palette {
    public static let night = Tone(0x141C30)
    /// Cards and groups.
    public static let card = Tone(0x1F2942)
    /// A key, a round button.
    public static let key = Tone(0x222D47)
    /// Under the finger, and what is chosen.
    public static let pressed = Tone(0x334162)
    /// Thin lines.
    public static let line = Tone(0x2F3B5A)
    public static let moon = Tone(0xEFE8DD)
    public static let mist = Tone(0xAAB4CD)
    /// Examples in empty fields.
    public static let hint = Tone(0x929FBD)
    public static let glow = Tone(0xFFB48C)
    public static let rose = Tone(0xEE8E9E)
    public static let venus = Tone(0x93CBDA)
    public static let marked = Tone(0x3C5080)
    public static let warning = Tone(0xFF9A98)

    /// The sixteen colours that programs ask for by number.
    public static let ansi: [Tone] = [
        Tone(0x2A344E), Tone(0xF58A8E), Tone(0x9CCB93), Tone(0xEFC27C),
        Tone(0x8FB4F2), Tone(0xD7A0E0), Tone(0x83CBD0), Tone(0xD9D5CC),
        Tone(0x8592B2), Tone(0xFFABAA), Tone(0xB9E2AE), Tone(0xFFDA9E),
        Tone(0xB4CDFF), Tone(0xEBC0F1), Tone(0xA9E4E6), Tone(0xFFFBF2),
    ]

    /// The tiles of the servers: the sky of one evening, from the last light to the first star. All carry the night as
    /// the colour of their sign.
    public static let tiles: [Tone] = [
        Tone(0xFFB48C), Tone(0x93CBDA), Tone(0xD7A0E0), Tone(0x9CCB93), Tone(0xEE8E9E), Tone(0xEFC27C), Tone(0x8FB4F2),
    ]

    /// Every pair of text and ground that the app draws outside of the terminal. The test insists on 4.5 for each.
    public static let textOnGround: [(name: String, text: Tone, ground: Tone)] = {
        var pairs: [(name: String, text: Tone, ground: Tone)] = []
        for (name, ground) in [("night", night), ("card", card), ("key", key), ("pressed", pressed)] {
            pairs.append(("moon on \(name)", moon, ground))
            pairs.append(("mist on \(name)", mist, ground))
            pairs.append(("glow on \(name)", glow, ground))
        }
        for (name, ground) in [("night", night), ("card", card)] {
            pairs.append(("venus on \(name)", venus, ground))
            pairs.append(("warning on \(name)", warning, ground))
            pairs.append(("hint on \(name)", hint, ground))
        }
        pairs.append(("moon on marked", moon, marked))
        pairs.append(("night on glow", night, glow))
        for (number, tile) in tiles.enumerated() { pairs.append(("night on tile \(number)", night, tile)) }
        return pairs
    }()
}

/// Which tile a new server gets: one that is not there yet, or the one that is there least often.
public enum Tiles {
    public static func next(taken: [Int], count: Int = Palette.tiles.count) -> Int {
        var often = Array(repeating: 0, count: count)
        for number in taken where often.indices.contains(number) { often[number] += 1 }
        let least = often.min() ?? 0
        return often.firstIndex(of: least) ?? 0
    }
}
