/// Two fingers on the text either change the size of the letters or push the terminal to the side. Which one it is
/// becomes clear after a few points, and from then on the other one keeps still.
public struct TwoFingers: Sendable {
    public enum Meaning: Sendable, Equatable { case open, size, side }

    public private(set) var meaning = Meaning.open

    public init() {}

    /// `x`, `y`: how far both together have moved. `scale`: how far they went apart.
    @discardableResult
    public mutating func move(x: Double, y: Double, scale: Double) -> Meaning {
        guard meaning == .open else { return meaning }
        if abs(scale - 1) > 0.12 {
            meaning = .size
        } else if abs(x) > 28, abs(x) > abs(y) * 1.6 {
            meaning = .side
        }
        return meaning
    }

    /// The fingers have left: which neighbour is wanted? 1: the next one, -1: the one before, 0: none.
    public func step(x: Double, velocity: Double, width: Double) -> Int {
        guard meaning == .side, width > 0 else { return 0 }
        let far = abs(x) > width * 0.22, fast = abs(velocity) > 350 && x * velocity > 0
        guard far || fast else { return 0 }
        return x < 0 ? 1 : -1
    }
}

/// How high the keyboard of the phone is. The panel takes its place in the same height, so that the text does not jump.
public struct KeyboardRoom: Sendable, Equatable {
    /// Upright and lying, measured from the lower edge of the screen. nil: not seen yet.
    private var upright: Double?
    private var lying: Double?

    public init() {}

    /// Reads what `stored` wrote.
    public init(stored: String) {
        let parts = stored.split(separator: " ").compactMap { Double($0) }
        guard parts.count == 2 else { return }
        if Self.isSane(parts[0]) { upright = parts[0] }
        if Self.isSane(parts[1]) { lying = parts[1] }
    }

    public var stored: String { "\(upright ?? 0) \(lying ?? 0)" }

    private static func isSane(_ height: Double) -> Bool { (140...700).contains(height) }

    /// Lower than a keyboard can be: only the bar that is left when a Bluetooth keyboard is connected.
    public mutating func saw(_ height: Double, width: Double, window: Double) {
        guard Self.isSane(height), height < window * 0.75 else { return }
        if width > window { lying = height } else { upright = height }
    }

    /// `bottom`: the room for the home bar.
    public func height(width: Double, window: Double, bottom: Double) -> Double {
        let isLying = width > window
        if let seen = isLying ? lying : upright, seen < window * 0.75 { return seen }
        // An iPad, a phone that lies, a phone that stands.
        if min(width, window) > 600 { return (isLying ? window * 0.42 : window * 0.3) }
        return isLying ? min(209, window * 0.55) : 260 + (bottom > 0 ? bottom + 41 : 0)
    }
}
