import Foundation
import NIOCore
import NIOPosix

/// Turns the errors of the network into something that a person can act on.
enum ConnectFailure {
    static func reason(for error: any Error, hasNetwork: Bool = NetworkCheck.hasAddress) -> CloseReason {
        if let error = error as? NIOConnectionError {
            let reasons = error.connectionErrors.map { reason(for: $0.error, hasNetwork: hasNetwork) }
            // One name may have several addresses. The most telling answer counts.
            for best in [CloseReason.refused, .noAnswer] where reasons.contains(best) { return best }
            if let first = reasons.first { return first }
            if error.dnsAError != nil || error.dnsAAAAError != nil {
                return hasNetwork ? .unknownAddress : .noInternet
            }
            return .noAnswer
        }
        if let error = error as? IOError { return reason(forCode: error.errnoCode, hasNetwork: hasNetwork) }
        if error is SocketAddressError.UnknownHost || error is SocketAddressError {
            return hasNetwork ? .unknownAddress : .noInternet
        }
        return .noAnswer
    }

    private static func reason(forCode code: CInt, hasNetwork: Bool) -> CloseReason {
        switch code {
        case ECONNREFUSED: return .refused
        case ECONNRESET: return .closedByServer("")
        case ENETUNREACH, ENETDOWN, EADDRNOTAVAIL: return hasNetwork ? .noAnswer : .noInternet
        default: return hasNetwork ? .noAnswer : .noInternet
        }
    }
}

enum NetworkCheck {
    /// Whether the device has any address by which it could reach others. False in flight mode.
    static var hasAddress: Bool {
        guard let devices = try? System.enumerateDevices() else { return true }
        return devices.contains { device in
            guard let address = device.address else { return false }
            switch address {
            case .v4(let v4):
                let bytes = withUnsafeBytes(of: v4.address.sin_addr.s_addr) { Array($0) }
                return bytes[0] != 127 && !(bytes[0] == 169 && bytes[1] == 254) && bytes[0] != 0
            case .v6(let v6):
                let bytes = withUnsafeBytes(of: v6.address.sin6_addr) { Array($0) }
                let isLinkLocal = bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80
                let isLoopback = bytes.dropLast().allSatisfy { $0 == 0 }
                return !isLinkLocal && !isLoopback
            case .unixDomainSocket: return false
            }
        }
    }
}
