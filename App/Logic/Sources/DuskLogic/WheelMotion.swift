import Foundation

/// Turns the movement of a finger into turns of a mouse wheel, for programs that scroll by themselves (tmux, htop,
/// less). After the finger has left, it runs on and slows down, as everything else on the phone does.
public struct WheelMotion: Sendable {
    /// How far the finger moves for one turn, in points.
    public var step: Double
    /// Speed that is left after one second of running on.
    static let slowdown = 0.06
    /// Slower than this many points a second is standing still.
    static let stop = 40.0
    /// A flick must not send a slow server hundreds of turns at once.
    static let mostTurnsPerFrame = 4

    private var rest = 0.0
    public private(set) var velocity = 0.0

    public init(step: Double) { self.step = max(step, 1) }

    public var isRunning: Bool { velocity != 0 }

    /// The finger is down again or a new movement begins.
    public mutating func begin() {
        rest = 0
        velocity = 0
    }

    /// Positive: the finger went down, so older text is wanted (wheel up). Returns turns with the same sign.
    public mutating func move(by distance: Double) -> Int { take(distance) }

    public mutating func release(velocity: Double) {
        self.velocity = abs(velocity) < 250 ? 0 : max(-6000, min(6000, velocity))
    }

    /// One frame of running on.
    public mutating func coast(for time: Double) -> Int {
        guard velocity != 0, time > 0 else { return 0 }
        let turns = take(velocity * min(time, 0.1))
        velocity *= pow(Self.slowdown, min(time, 0.1))
        if abs(velocity) < Self.stop { velocity = 0 }
        return turns
    }

    private mutating func take(_ distance: Double) -> Int {
        rest += distance
        let turns = (rest / step).rounded(.towardZero)
        rest -= turns * step
        let most = Double(Self.mostTurnsPerFrame)
        return Int(max(-most, min(most, turns)))
    }
}
