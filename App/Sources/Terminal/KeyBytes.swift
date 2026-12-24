import DuskLogic
import SwiftTerm
import TerminalCore
import UIKit

extension KeyModifiers {
    init(control: Bool, alt: Bool) {
        self = []
        if control { insert(.control) }
        if alt { insert(.alt) }
    }
}

extension KeyID {
    /// The key as Core knows it. nil for signs and combinations.
    var special: (key: SpecialKey, modifiers: KeyModifiers)? {
        switch self {
        case .esc: (.escape, [])
        case .tab: (.tab, [])
        case .backTab: (.tab, .shift)
        case .enter: (.enter, [])
        case .backspace: (.backspace, [])
        case .up: (.up, [])
        case .down: (.down, [])
        case .left: (.left, [])
        case .right: (.right, [])
        case .home: (.home, [])
        case .end: (.end, [])
        case .insert: (.insert, [])
        case .delete: (.delete, [])
        case .pageUp: (.pageUp, [])
        case .pageDown: (.pageDown, [])
        case .f1: (.f1, [])
        case .f2: (.f2, [])
        case .f3: (.f3, [])
        case .f4: (.f4, [])
        case .f5: (.f5, [])
        case .f6: (.f6, [])
        case .f7: (.f7, [])
        case .f8: (.f8, [])
        case .f9: (.f9, [])
        case .f10: (.f10, [])
        case .f11: (.f11, [])
        case .f12: (.f12, [])
        default: nil
        }
    }
}

/// The two things that SwiftTerm does not do with a Bluetooth keyboard: F12, and Ctrl or Option while the keyboard is
/// Cyrillic. There the place of the key counts, as on a computer: the key on which C stands gives Ctrl+C.
@MainActor
enum HardwareKeys {
    static func bytes(_ key: UIKey) -> [UInt8]? {
        let flags = key.modifierFlags
        guard !flags.contains(.command) else { return nil }
        var modifiers = KeyModifiers(control: flags.contains(.control), alt: flags.contains(.alternate))
        if key.keyCode == .keyboardF12 {
            if flags.contains(.shift) { modifiers.insert(.shift) }
            return TerminalCore.KeyBytes.special(.f12, modifiers)
        }
        guard !modifiers.isEmpty, let typed = key.charactersIgnoringModifiers.first, !typed.isASCII,
            let latin = latin(key.keyCode)
        else { return nil }
        let bytes = TerminalCore.KeyBytes.text(String(latin), modifiers)
        return bytes.isEmpty ? nil : bytes
    }

    private static func latin(_ code: UIKeyboardHIDUsage) -> Character? {
        let first = UIKeyboardHIDUsage.keyboardA.rawValue
        guard (first...UIKeyboardHIDUsage.keyboardZ.rawValue).contains(code.rawValue) else { return nil }
        return Character(UnicodeScalar(UInt8(ascii: "a") + UInt8(code.rawValue - first)))
    }
}
