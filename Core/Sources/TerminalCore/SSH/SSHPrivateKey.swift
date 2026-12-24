import Crypto
import Foundation
import NIOCore

public enum SSHKeyError: Error, Sendable, Equatable {
    /// This text is not a key.
    case notAKey
    /// This is the public half. The private one is needed.
    case publicKeyGiven
    /// The key is protected by a passphrase and none was given.
    case passphraseNeeded
    case wrongPassphrase
    /// A real key, but of a kind that is not supported (RSA, for example).
    case unsupportedKind(String)
    /// It begins like a key, but the rest makes no sense. Often a part is missing after copying.
    case damaged
}

/// An Ed25519 key for logging in. Printing it, logging it or looking at it with a mirror shows only the public half.
public struct SSHPrivateKey: Sendable {
    let key: Curve25519.Signing.PrivateKey
    /// The words at the end of the public line, by which people recognise a key.
    public var comment: String

    init(key: Curve25519.Signing.PrivateKey, comment: String) {
        self.key = key
        self.comment = comment
    }

    /// A new key.
    public init(comment: String) {
        self.init(key: Curve25519.Signing.PrivateKey(), comment: comment)
    }
}

extension SSHPrivateKey {
    /// The line for `~/.ssh/authorized_keys` on the server. Not secret.
    public var publicLine: String {
        let line = "ssh-ed25519 " + Data(publicBlob.readableBytesView).base64EncodedString()
        let words = comment.harmless().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.isEmpty ? line : line + " " + words
    }

    public var fingerprint: String {
        HostKey(algorithm: "ssh-ed25519", base64: Data(publicBlob.readableBytesView).base64EncodedString()).fingerprint
    }

    private var publicBlob: ByteBuffer {
        var blob = ByteBuffer()
        blob.writeSSHText("ssh-ed25519")
        blob.writeSSHBytes(key.publicKey.rawRepresentation)
        return blob
    }

    private static let begin = "BEGIN OPENSSH PRIVATE KEY"
    private static let end = "END OPENSSH PRIVATE KEY"
    private static let magic = Array("openssh-key-v1\0".utf8)

    /// The whole key as `ssh-keygen` writes it, without a passphrase. **Secret**: only for the Keychain.
    public var openSSHText: String {
        var secret = ByteBuffer()
        let check = UInt32.random(in: 0...UInt32.max)
        secret.writeInteger(check)
        secret.writeInteger(check)
        secret.writeSSHText("ssh-ed25519")
        secret.writeSSHBytes(key.publicKey.rawRepresentation)
        secret.writeSSHBytes(key.rawRepresentation + key.publicKey.rawRepresentation)
        secret.writeSSHText(comment)
        var padding: UInt8 = 1
        while secret.readableBytes % 8 != 0 {
            secret.writeInteger(padding)
            padding += 1
        }
        var file = ByteBuffer(bytes: Self.magic)
        file.writeSSHText("none")
        file.writeSSHText("none")
        file.writeSSHText("")
        file.writeInteger(UInt32(1))
        file.writeSSHBytes(publicBlob.readableBytesView)
        file.writeSSHBytes(secret.readableBytesView)
        let letters = Array(Data(file.readableBytesView).base64EncodedString())
        let lines = stride(from: 0, to: letters.count, by: 70).map { String(letters[$0..<min($0 + 70, letters.count)]) }
        return "-----\(Self.begin)-----\n" + lines.joined(separator: "\n") + "\n-----\(Self.end)-----\n"
    }

    /// Reads a key as it is pasted: with lost line breaks, with spaces, with dashes that the phone made "prettier".
    ///
    /// Opening a key with a passphrase is slow on purpose (up to a second), so do not do it on the main thread.
    public init(openSSH text: String, passphrase: String? = nil) throws(SSHKeyError) {
        let words = text.split(whereSeparator: \.isWhitespace)
        if let first = words.first, words.count >= 2, first.hasPrefix("ssh-") || first.hasPrefix("ecdsa-") {
            throw .publicKeyGiven
        }
        guard let begin = text.range(of: Self.begin) else {
            if text.contains("PuTTY-User-Key-File") { throw .unsupportedKind("PuTTY") }
            for (sign, kind) in [("RSA PRIVATE", "RSA"), ("EC PRIVATE", "ECDSA"), ("DSA PRIVATE", "DSA"),
                ("PRIVATE KEY", "PKCS#8")] where text.contains("BEGIN " + sign) || text.contains(sign + "-----")
            {
                throw .unsupportedKind(kind)
            }
            throw .notAKey
        }
        guard let end = text.range(of: Self.end, range: begin.upperBound..<text.endIndex) else { throw .damaged }
        let base64 = text[begin.upperBound..<end.lowerBound].unicodeScalars.filter {
            $0.isASCII && $0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "+" || $0 == "/" || $0 == "="
        }
        guard let data = Data(base64Encoded: String(String.UnicodeScalarView(base64))) else { throw .damaged }
        self = try Self.read(ByteBuffer(bytes: data), passphrase: passphrase)
    }

    private static func read(_ data: ByteBuffer, passphrase: String?) throws(SSHKeyError) -> SSHPrivateKey {
        var file = data
        guard file.readBytes(length: magic.count) == magic, let cipher = file.readSSHText(),
            let kdf = file.readSSHText(), let options = file.readSSHBytes(),
            let count = file.readInteger(as: UInt32.self), count == 1, var blob = file.readSSHBytes().map(ByteBuffer.init(bytes:)),
            let kind = blob.readSSHText(), var secret = file.readSSHBytes()
        else { throw .damaged }
        guard kind == "ssh-ed25519" else {
            throw .unsupportedKind(kind == "ssh-rsa" ? "RSA" : kind.hasPrefix("ecdsa") ? "ECDSA" : kind.harmless(limit: 60))
        }
        let isLocked = cipher != "none"
        if isLocked {
            guard let passphrase, !passphrase.isEmpty else { throw .passphraseNeeded }
            secret = try unlock(secret, cipher: cipher, kdf: kdf, options: options, passphrase: passphrase)
        }

        var inside = ByteBuffer(bytes: secret)
        guard let check = inside.readInteger(as: UInt32.self), let same = inside.readInteger(as: UInt32.self),
            check == same
        else { throw isLocked ? .wrongPassphrase : .damaged }
        guard inside.readSSHText() == kind, let publicPart = inside.readSSHBytes(), let both = inside.readSSHBytes(),
            both.count == 64, let comment = inside.readSSHText(),
            let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: both.prefix(32)),
            Array(key.publicKey.rawRepresentation) == publicPart
        else { throw .damaged }
        return SSHPrivateKey(key: key, comment: comment)
    }

    private static func unlock(
        _ secret: [UInt8], cipher: String, kdf: String, options: [UInt8], passphrase: String
    ) throws(SSHKeyError) -> [UInt8] {
        guard kdf == "bcrypt", cipher == "aes256-ctr" || cipher == "aes256-cbc" else {
            throw .unsupportedKind(cipher.harmless(limit: 60))
        }
        var options = ByteBuffer(bytes: options)
        // ssh-keygen takes 16 or 24 rounds by itself. A thousand would take a minute.
        guard let salt = options.readSSHBytes(), let rounds = options.readInteger(as: UInt32.self),
            (1...1000).contains(rounds), !secret.isEmpty, secret.count % 16 == 0
        else { throw .damaged }
        let bytes = KeyFileDecryption.bcryptKey(
            passphrase: Array(passphrase.utf8), salt: salt, rounds: Int(rounds), length: 48)
        let aes = KeyFileDecryption.AES256(key: Array(bytes[..<32]))
        let start = Array(bytes[32...])
        return cipher == "aes256-ctr" ? aes.counterMode(secret, start: start) : aes.decryptChained(secret, start: start)
    }
}

extension SSHPrivateKey: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "Ed25519 key (hidden)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
