import DuskLogic
import Foundation
import Observation

/// What somebody has set. Nothing here is secret.
@MainActor @Observable
final class AppSettings {
    static let shared = AppSettings()

    enum DoubleTap: String, CaseIterable, Identifiable {
        case tab, backTab, escape, enter, nothing
        var id: String { rawValue }
    }

    enum Pace: String, CaseIterable, Identifiable {
        case slow, normal, fast
        var id: String { rawValue }
        /// How many rows the finger moves for one turn of the wheel.
        var rows: Double {
            switch self {
            case .slow: 4
            case .normal: 2.5
            case .fast: 1.25
            }
        }
    }

    enum Cursor: String, CaseIterable, Identifiable {
        case block, bar, underline
        var id: String { rawValue }
    }

    static let letterSizes = 7.0...28.0
    static let standardLetterSize = 12.0

    /// Tells the terminals that are open that something has changed.
    @ObservationIgnored var onChange: (() -> Void)?

    var letterSize: Double { didSet { save(letterSize, "letterSize") } }
    var doubleTap: DoubleTap { didSet { save(doubleTap.rawValue, "doubleTap") } }
    var vibration: Bool { didSet { save(vibration, "vibration") } }
    var pace: Pace { didSet { save(pace.rawValue, "pace") } }
    var cursor: Cursor { didSet { save(cursor.rawValue, "cursor") } }
    var cursorBlinks: Bool { didSet { save(cursorBlinks, "cursorBlinks") } }
    var staysAwake: Bool { didSet { save(staysAwake, "staysAwake") } }
    /// Offers the rest of a line above the keys.
    var suggests: Bool { didSet { save(suggests, "suggests") } }
    /// A shared `screen` takes the size of this phone by itself.
    var fitsScreen: Bool { didSet { save(fitsScreen, "fitsScreen") } }
    var locksApp: Bool { didSet { save(locksApp, "locksApp") } }
    var keyRow: KeyRow { didSet { save(keyRow.stored, "keyRow") } }
    var theme: Theme {
        didSet {
            look = theme.look
            save(theme.id, "theme")
        }
    }
    /// The colours around the text, calculated once from the theme.
    private(set) var look: Look
    /// Has seen what the small bars at the top of the terminal are for.
    var knowsPills: Bool { didSet { save(knowsPills, "knowsPills") } }
    @ObservationIgnored var keyboardRoom: KeyboardRoom {
        didSet { if keyboardRoom != oldValue { store.set(keyboardRoom.stored, forKey: "keyboardRoom") } }
    }
    /// The state of the clipboard when the app was left, or when it was pasted. nil: never seen.
    @ObservationIgnored var knownClipboard: Int? { didSet { store.set(knownClipboard, forKey: "knownClipboard") } }

    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        func value<Value>(_ name: String, _ standard: Value) -> Value { store.object(forKey: name) as? Value ?? standard }
        let size: Double = value("letterSize", Self.standardLetterSize)
        letterSize = min(max(size, Self.letterSizes.lowerBound), Self.letterSizes.upperBound)
        doubleTap = DoubleTap(rawValue: value("doubleTap", "")) ?? .tab
        vibration = value("vibration", true)
        pace = Pace(rawValue: value("pace", "")) ?? .normal
        cursor = Cursor(rawValue: value("cursor", "")) ?? .block
        cursorBlinks = value("cursorBlinks", false)
        staysAwake = value("staysAwake", true)
        suggests = value("suggests", true)
        fitsScreen = value("fitsScreen", true)
        locksApp = value("locksApp", false)
        keyRow = KeyRow(stored: value("keyRow", ""))
        let theme = Theme.named(value("theme", ""))
        self.theme = theme
        look = theme.look
        knowsPills = value("knowsPills", false)
        keyboardRoom = KeyboardRoom(stored: value("keyboardRoom", ""))
        knownClipboard = store.object(forKey: "knownClipboard") as? Int
    }

    func changeLetters(by step: Double) {
        letterSize = min(max(letterSize + step, Self.letterSizes.lowerBound), Self.letterSizes.upperBound)
    }

    private func save(_ value: Any, _ name: String) {
        store.set(value, forKey: name)
        onChange?()
    }
}
