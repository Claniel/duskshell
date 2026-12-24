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
}

/// The only place where the colours of the app stand. DESIGN.md says why they are what they are.
public enum Palette {
    public static let sky = Tone(0x141C30)
    public static let lift = Tone(0x1E2840)
    public static let ground = Tone(0x271E2C)
    public static let key = Tone(0x3D3045)
    public static let pressed = Tone(0x5B4965)
    public static let moon = Tone(0xEFE8DD)
    public static let mist = Tone(0xAAB4CD)
    /// Examples in empty fields.
    public static let hint = Tone(0x8E9BB9)
    public static let heather = Tone(0xC3B2C6)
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

    /// Every pair of text and ground that the app draws. The test insists on 4.5 for each.
    public static let textOnGround: [(name: String, text: Tone, ground: Tone)] = [
        ("moon on sky", moon, sky), ("moon on lift", moon, lift), ("moon on ground", moon, ground),
        ("moon on key", moon, key), ("moon on pressed", moon, pressed), ("moon on marked", moon, marked),
        ("mist on sky", mist, sky), ("mist on lift", mist, lift),
        ("hint on lift", hint, lift),
        ("heather on ground", heather, ground), ("heather on key", heather, key),
        ("glow on sky", glow, sky), ("glow on lift", glow, lift), ("glow on ground", glow, ground),
        ("glow on key", glow, key), ("ground on glow", ground, glow),
        ("venus on sky", venus, sky), ("venus on lift", venus, lift), ("venus on ground", venus, ground),
        ("warning on sky", warning, sky), ("warning on lift", warning, lift), ("warning on ground", warning, ground),
    ]
}
