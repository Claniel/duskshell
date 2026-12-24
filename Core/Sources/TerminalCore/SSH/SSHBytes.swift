import NIOCore

/// Reading and writing the simple building blocks of SSH messages (RFC 4251, section 5).
/// Everything here may come from a server that lies: a read that does not fit gives nil, never a crash.
extension ByteBuffer {
    mutating func readSSHBytes() -> [UInt8]? {
        guard let length = getInteger(at: readerIndex, as: UInt32.self), Int(length) <= readableBytes - 4 else {
            return nil
        }
        moveReaderIndex(forwardBy: 4)
        return readBytes(length: Int(length))
    }

    mutating func readSSHText() -> String? {
        readSSHBytes().map { String(decoding: $0, as: UTF8.self) }
    }

    mutating func writeSSHBytes(_ bytes: some Collection<UInt8>) {
        writeInteger(UInt32(bytes.count))
        writeBytes(bytes)
    }

    mutating func writeSSHText(_ text: String) {
        writeInteger(UInt32(text.utf8.count))
        writeString(text)
    }
}

enum SSHMessageNumber {
    static let disconnect: UInt8 = 1
    static let ignore: UInt8 = 2
    static let keyExchangeInit: UInt8 = 20
    static let newKeys: UInt8 = 21
    static let loginRequest: UInt8 = 50
    static let loginFailure: UInt8 = 51
    static let loginQuestions: UInt8 = 60
    static let loginAnswers: UInt8 = 61
    static let globalRequest: UInt8 = 80
    static let requestSuccess: UInt8 = 81
    static let requestFailure: UInt8 = 82
}

extension String {
    /// Text from a server that is shown to a person. Control characters could move the cursor or
    /// rename windows, so only line breaks and tabs stay.
    func harmless(limit: Int = 4000) -> String {
        var result = String.UnicodeScalarView()
        for scalar in unicodeScalars.prefix(limit) {
            if scalar == "\n" || scalar == "\t" || !(scalar.value < 0x20 || (0x7F...0x9F).contains(scalar.value)) {
                result.append(scalar)
            }
        }
        return String(result)
    }
}
