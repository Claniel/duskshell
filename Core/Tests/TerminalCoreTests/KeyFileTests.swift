import Foundation
import Testing

@testable import TerminalCore

/// The parts of `Fixtures/keys.txt`, all made by a real `ssh-keygen`.
struct KeyFixtures {
    let parts: [String: String]

    init() throws {
        let url = try #require(Bundle.module.url(forResource: "Fixtures/keys.txt", withExtension: nil))
        var parts: [String: String] = [:]
        var name = ""
        for line in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n") {
            if line.hasPrefix("=== ") || line.hasPrefix("--- ") {
                name = String(line.dropFirst(4))
            } else {
                parts[name, default: ""] += line.replacingOccurrences(of: "PRIVATE-KEY", with: "PRIVATE KEY") + "\n"
            }
        }
        self.parts = parts
    }

    subscript(_ name: String) -> String { parts[name] ?? "" }
}

@Suite struct KeyFileTests {
    let files: KeyFixtures

    init() throws { files = try KeyFixtures() }

    private func problem(_ text: String, passphrase: String? = nil) -> SSHKeyError? {
        do {
            _ = try SSHPrivateKey(openSSH: text, passphrase: passphrase)
            return nil
        } catch { return error }
    }

    @Test(arguments: [("plain", nil), ("ctr", "тайна фраза"), ("cbc", "secret")])
    func readsWhatSSHKeygenWrote(_ name: String, _ passphrase: String?) throws {
        let key = try SSHPrivateKey(openSSH: files[name], passphrase: passphrase)
        #expect(key.publicLine + "\n" == files[name + ".pub"])
        #expect(files[name + ".fp"].contains(key.fingerprint + " "))
    }

    @Test func saysWhatIsWrong() {
        #expect(problem(files["ctr"]) == .passphraseNeeded)
        #expect(problem(files["ctr"], passphrase: "") == .passphraseNeeded)
        #expect(problem(files["ctr"], passphrase: "wrong") == .wrongPassphrase)
        #expect(problem(files["cbc"], passphrase: "wrong") == .wrongPassphrase)
        #expect(problem(files["chacha"], passphrase: "secret") == .unsupportedKind("chacha20-poly1305@openssh.com"))
        #expect(problem(files["rsa"]) == .unsupportedKind("RSA"))
        #expect(problem(files["ec"]) == .unsupportedKind("ECDSA"))
        #expect(problem(files["pem"]) == .unsupportedKind("RSA"))
        #expect(problem(files["plain.pub"]) == .publicKeyGiven)
        #expect(problem("PuTTY-User-Key-File-3: ssh-ed25519") == .unsupportedKind("PuTTY"))
        #expect(problem("hello") == .notAKey)
        #expect(problem("") == .notAKey)
        #expect(problem(String(files["plain"].prefix(200))) == .damaged)
    }

    @Test func survivesThePhone() throws {
        let key = files["plain"]
        for text in [
            key.replacingOccurrences(of: "\n", with: " "), key.replacingOccurrences(of: "\n", with: "\r\n"),
            key.replacingOccurrences(of: "-----", with: "\u{2014}\u{2014}-"), "Here it is:\n\n  " + key + "\nregards",
        ] {
            #expect(try SSHPrivateKey(openSSH: text).comment == "plain@key")
        }
    }

    @Test func aNewKeyCanBeWrittenAndReadAgain() throws {
        let key = SSHPrivateKey(comment: "phone  of\nIvan")
        let again = try SSHPrivateKey(openSSH: key.openSSHText)
        #expect(again.publicLine == key.publicLine)
        #expect(key.publicLine.hasSuffix(" phone of Ivan"))
        #expect(!key.publicLine.contains("\n"))
        #expect(SSHPrivateKey(comment: "").publicLine != key.publicLine)
    }

    /// A file can be broken in any way. The answer is an error, never a crash.
    @Test func brokenFiles() throws {
        let text = files["plain"]
        let body = text.components(separatedBy: "\n").filter { !$0.contains("-----") }.joined()
        let bytes = try #require(Data(base64Encoded: body))
        for round in 0..<4000 {
            var broken = Array(bytes)
            switch round % 4 {
            case 0: broken[Int.random(in: 0..<broken.count)] = .random(in: 0...255)
            case 1: broken.removeLast(Int.random(in: 1...broken.count))
            case 2: broken.insert(.random(in: 0...255), at: Int.random(in: 0...broken.count))
            default: for index in broken.indices.dropFirst(15) where Int.random(in: 0..<20) == 0 { broken[index] = 0xFF }
            }
            _ = problem("-----BEGIN OPENSSH PRIVATE KEY-----\n\(Data(broken).base64EncodedString())\n-----END OPENSSH PRIVATE KEY-----")
        }
    }
}

@Suite struct SecretsTests {
    private func everything(_ value: Any) -> String {
        var text = "\(value) \(String(describing: value)) \(String(reflecting: value))"
        dump(value, to: &text, maxDepth: 8)
        return text
    }

    @Test func passwordsAndKeysAreNeverPrinted() throws {
        let key = SSHPrivateKey(comment: "c")
        let raw = key.key.rawRepresentation
        let secrets = ["hunter2", raw.base64EncodedString(), raw.map { String(format: "%02x", $0) }.joined()]
        let server = Server(host: "h", username: "u")
        let values: [Any] = [
            Credentials.password("hunter2"), Credentials.key(key, password: "hunter2"), key,
            Optional(Credentials.password("hunter2")) as Any, [Credentials.password("hunter2")],
            SSHConnection(server: server, credentials: .password("hunter2"), knownHosts: TemporaryKnownHosts()),
        ]
        for value in values {
            let text = everything(value)
            for secret in secrets { #expect(!text.contains(secret), "\(type(of: value))") }
        }
    }
}
