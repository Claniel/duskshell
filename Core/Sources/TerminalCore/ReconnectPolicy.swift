/// Decides whether a broken connection is made again without asking.
///
/// Make one per open terminal, tell it about `.ready`, and ask it after every `.closed`.
public struct ReconnectPolicy: Sendable, Equatable {
    public enum Decision: Sendable, Equatable {
        /// Make a new connection after this time (zero at first).
        case again(after: Duration)
        /// Show the reason. Only a person can go on.
        case stop
    }

    private static let pauses: [Duration] = [
        .zero, .seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(15), .seconds(30),
    ]
    /// After about ten minutes of trying it gives up.
    private static let mostTries = 24

    private var wasReady = false
    private var tries = 0

    public init() {}

    public mutating func isReady() {
        wasReady = true
        tries = 0
    }

    /// The app is in front again, or the network is back: begin with the short pauses again.
    public mutating func refresh() { tries = 0 }

    public mutating func decide(after reason: CloseReason) -> Decision {
        // Somebody who never got in has to see why. Trying again by itself could also get the address banned.
        guard wasReady, reason.mayPass, tries < Self.mostTries else { return .stop }
        let pause = Self.pauses[min(tries, Self.pauses.count - 1)]
        tries += 1
        return .again(after: pause)
    }
}

extension CloseReason {
    /// Whether the same try may work a moment later, without anybody doing anything.
    public var mayPass: Bool {
        switch self {
        case .noInternet, .unknownAddress, .noAnswer, .refused, .lost, .closedByServer: true
        case .notSSH, .unsupported, .hostKeyChanged, .hostKeyNotTrusted, .wrongPassword, .keyNotAccepted,
            .passwordNotAllowed, .moreStepsNeeded, .ended, .closed:
            false
        }
    }
}
