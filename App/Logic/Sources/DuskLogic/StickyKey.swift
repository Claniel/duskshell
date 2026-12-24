/// `ctrl` and `alt` on the screen: one tap for the next key, a second tap keeps them on, a third switches them off.
public enum StickyKey: Sendable, Equatable {
    case off, once, locked

    public mutating func tap() {
        switch self {
        case .off: self = .once
        case .once: self = .locked
        case .locked: self = .off
        }
    }

    /// A key was sent.
    public mutating func used() {
        if self == .once { self = .off }
    }

    public var isOn: Bool { self != .off }
}
