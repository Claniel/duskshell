import Foundation
import TerminalCore

extension SavedKey {
    /// The secret half from the Keychain.
    static func read(_ text: String) -> SSHPrivateKey? { try? SSHPrivateKey(openSSH: text) }

    /// A new Ed25519 key: what is shown, and what goes into the Keychain.
    static func make(name: String) -> (key: SavedKey, secret: String) {
        let key = SSHPrivateKey(comment: "phone")
        return (SavedKey(name: name, publicLine: key.publicLine), key.openSSHText)
    }

    /// An OpenSSH key that somebody has copied. In the Keychain it lies without its passphrase, the phone protects it.
    /// Opening a protected key takes up to a second.
    static func paste(_ text: String, passphrase: String, name: String) async throws -> (key: SavedKey, secret: String) {
        let key = try await Task.detached { try SSHPrivateKey(openSSH: text, passphrase: passphrase.isEmpty ? nil : passphrase) }.value
        return (SavedKey(name: name, publicLine: key.publicLine), key.openSSHText)
    }
}

extension SSHKeyError {
    var words: String {
        switch self {
        case .notAKey: T("This is not a key. It has to begin with “%@”.", "-----BEGIN OPENSSH PRIVATE KEY-----")
        case .publicKeyGiven: T("This is the public half. The other file is needed, the one without “%@”.", ".pub")
        case .passphraseNeeded: T("The key is protected. Type its passphrase.")
        case .wrongPassphrase: T("The passphrase is wrong.")
        case .unsupportedKind("PuTTY"): T("This is a key for PuTTY. Open it in PuTTYgen, choose “%@”, and paste that file.", "Export OpenSSH key")
        case .unsupportedKind(let kind):
            T("The app cannot log in with this kind of key (%@), only with Ed25519. Go back, choose “Make a new key”, and add its public line on the server.", kind)
        case .damaged: T("A part of the key is missing. Copy it again, with the first and the last line.")
        }
    }
}
