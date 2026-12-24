import NIOCore
import NIOSSH

/// Stands around one of the library's own ciphers and shows every message to the `Wire`, after it was
/// decrypted and verified, or before it is encrypted. The encryption is done by the library alone.
class TappedCipher: NIOSSHTransportProtection {
    enum Problem: Error { case notInUse }

    class var original: (any NIOSSHTransportProtection.Type)? { nil }

    static var cipherName: String { original?.cipherName ?? "none" }
    static var macName: String? { original?.macName }
    static var cipherBlockSize: Int { original?.cipherBlockSize ?? blockSize }
    static var keySizes: ExpectedKeySizes {
        original?.keySizes ?? ExpectedKeySizes(ivSize: 12, encryptionKeySize: 32, macKeySize: 16)
    }

    static let blockSize = 16

    let inner: any NIOSSHTransportProtection
    private weak var wire: Wire?

    var macBytes: Int { inner.macBytes }
    var lengthEncrypted: Bool { inner.lengthEncrypted }

    required init(initialKeys: NIOSSHSessionKeys) throws {
        guard let original = Self.original, let wire = Wire.current?.value else { throw Problem.notInUse }
        inner = try original.init(initialKeys: initialKeys)
        self.wire = wire
        wire.madeCipher(self)
    }

    func updateKeys(_ newKeys: NIOSSHSessionKeys) throws { try inner.updateKeys(newKeys) }

    func decryptFirstBlock(_ source: inout ByteBuffer) throws { try inner.decryptFirstBlock(&source) }

    func decryptAndVerifyRemainingPacket(_ source: inout ByteBuffer, sequenceNumber: UInt32) throws -> ByteBuffer {
        let message = try inner.decryptAndVerifyRemainingPacket(&source, sequenceNumber: sequenceNumber)
        return wire?.received(message) ?? message
    }

    func encryptPacket(_ destination: inout ByteBuffer, sequenceNumber: UInt32) throws {
        if let message = Self.message(in: destination), let other = wire?.sending(message, with: self) {
            var packet = Self.packet(around: other)
            destination.moveWriterIndex(to: destination.readerIndex)
            destination.writeBuffer(&packet)
        }
        try inner.encryptPacket(&destination, sequenceNumber: sequenceNumber)
    }

    /// The message inside of a packet that is not encrypted yet.
    static func message(in packet: ByteBuffer) -> ByteBuffer? {
        guard let length = packet.getInteger(at: packet.readerIndex, as: UInt32.self),
            let padding = packet.getInteger(at: packet.readerIndex + 4, as: UInt8.self),
            Int(length) > Int(padding) + 1
        else { return nil }
        return packet.getSlice(at: packet.readerIndex + 5, length: Int(length) - Int(padding) - 1)
    }

    /// RFC 4253, section 6: length, length of the padding, message, padding. For AES-GCM everything but the
    /// length has to fill whole blocks (RFC 5647).
    static func packet(around message: ByteBuffer) -> ByteBuffer {
        var padding = blockSize - (message.readableBytes + 1) % blockSize
        if padding < 4 { padding += blockSize }
        var packet = ByteBuffer()
        packet.reserveCapacity(5 + message.readableBytes + padding + Wire.tagLength)
        packet.writeInteger(UInt32(1 + message.readableBytes + padding))
        packet.writeInteger(UInt8(padding))
        packet.writeImmutableBuffer(message)
        var random = SystemRandomNumberGenerator()
        packet.writeBytes((0..<padding).map { _ in UInt8.random(in: 0...255, using: &random) })
        return packet
    }

    /// For `SSHClientConfiguration`. Only what the library brings along, in its order.
    static var all: [any NIOSSHTransportProtection.Type] {
        ([TappedAES256.self, TappedAES128.self] as [TappedCipher.Type]).filter { $0.original != nil }
    }

    fileprivate static func bundled(_ name: String) -> (any NIOSSHTransportProtection.Type)? {
        Constants.bundledTransportProtectionSchemes.first { $0.cipherName == name && $0.cipherBlockSize == blockSize }
    }
}

final class TappedAES256: TappedCipher {
    override class var original: (any NIOSSHTransportProtection.Type)? { bundled("aes256-gcm@openssh.com") }
}

final class TappedAES128: TappedCipher {
    override class var original: (any NIOSSHTransportProtection.Type)? { bundled("aes128-gcm@openssh.com") }
}
