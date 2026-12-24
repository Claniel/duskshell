/// Why a connection is over. Every case is something a person can act on.
public enum CloseReason: Sendable, Equatable, Hashable {
    // Not reached
    /// The phone has no network at all.
    case noInternet
    /// There is no server with this name.
    case unknownAddress
    /// Nobody answers at this address: switched off, wrong address, a firewall, or (for an address
    /// in the own network) the permission "Local Network" is missing on the phone.
    case noAnswer
    /// The computer is there, but nothing listens on this port.
    case refused
    /// Something listens on this port, but it does not speak SSH.
    case notSSH
    /// The server only offers encryption, or a kind of host key, that is not supported.
    case unsupported

    // Not let in
    /// The key of the server is not the one from last time, and the person did not accept the new one.
    case hostKeyChanged
    /// First visit, and the person did not trust the fingerprint.
    case hostKeyNotTrusted
    case wrongPassword
    /// The server does not know this key.
    case keyNotAccepted
    /// The server does not allow passwords, only keys.
    case passwordNotAllowed
    /// The server asks for more than we can give, for example a code from another device.
    case moreStepsNeeded

    // Over
    /// The program on the server has ended. `status` is nil if the server gave none (a signal, for example).
    case ended(status: Int?)
    /// The connection broke. The work on the server may go on.
    case lost
    /// The server closed the connection and said why, or closed it before the login was done (then the text is empty).
    case closedByServer(String)
    /// `close()` was called.
    case closed
}
