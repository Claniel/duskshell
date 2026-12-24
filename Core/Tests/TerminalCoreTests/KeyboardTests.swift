import Foundation
import Testing

@testable import TerminalCore

private func fixture(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil))
    return try String(contentsOf: url, encoding: .utf8)
}

private func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

@Suite struct KeyboardTests {
    private static let names: [String: SpecialKey] = [
        "Escape": .escape, "Tab": .tab, "Return": .enter, "BackSpace": .backspace, "Up": .up, "Down": .down,
        "Right": .right, "Left": .left, "Home": .home, "End": .end, "Insert": .insert, "Delete": .delete,
        "Prior": .pageUp, "Next": .pageDown, "F1": .f1, "F2": .f2, "F3": .f3, "F4": .f4, "F5": .f5, "F6": .f6,
        "F7": .f7, "F8": .f8, "F9": .f9, "F10": .f10, "F11": .f11, "F12": .f12,
    ]
    private static let letters: [String: String] = [
        "space": " ", "slash": "/", "minus": "-", "bracketleft": "[", "backslash": "\\", "bracketright": "]",
        "asciicircum": "^", "underscore": "_", "question": "?", "at": "@", "grave": "`",
    ]

    @Test func sameAsTheRecordingOfXterm() throws {
        var compared = 0
        var seen: Set<SpecialKey> = []
        for line in try fixture("xterm.txt").split(separator: "\n") where !line.hasPrefix("#") {
            let parts = line.split(separator: " ").map(String.init)
            var names = parts[1].split(separator: "+").map(String.init)
            let key = names.removeLast()
            var modifiers: KeyModifiers = []
            if names.contains("shift") { modifiers.insert(.shift) }
            if names.contains("alt") { modifiers.insert(.alt) }
            if names.contains("ctrl") { modifiers.insert(.control) }

            let bytes: [UInt8]
            if parts[0] == "text" {
                // The only difference on purpose: ctrl and - is what people press for ctrl and _ (undo).
                if key == "minus", modifiers.contains(.control) { continue }
                bytes = KeyBytes.text(Self.letters[key] ?? key, modifiers)
            } else {
                let special = try #require(Self.names[key])
                seen.insert(special)
                bytes = KeyBytes.special(special, modifiers, applicationCursor: parts[0] == "application")
            }
            #expect(hex(bytes) == parts[2], "\(line)")
            compared += 1
        }
        #expect(compared > 400)
        #expect(seen == Set(SpecialKey.allCases))
    }

    @Test func controlWithCyrillic() {
        for letter in ["с", "С", "c", "C", "ц"] { #expect(KeyBytes.text(letter, .control) == [3], "\(letter)") }
        let expected: [(String, UInt8)] = [
            ("д", 4), ("з", 26), ("р", 18), ("л", 12), ("а", 1), ("е", 5), ("ш", 23), ("у", 21), ("к", 11), ("ь", 24),
            ("ж", 24), ("т", 20), ("в", 22), ("б", 2), ("ѝ", 9),
        ]
        for (letter, byte) in expected { #expect(KeyBytes.text(letter, .control) == [byte], "\(letter)") }
    }

    @Test func aLetterWithoutPartnerSendsNothing() {
        #expect(KeyBytes.text("щ", .control) == [])
        #expect(KeyBytes.text("€", .control) == [])
        #expect(KeyBytes.text("👍", .control) == [])
    }

    /// Ctrl+S freezes a terminal. No Cyrillic letter may lead there.
    @Test func noCyrillicLetterFreezesTheTerminal() {
        for value in 0x0400...0x04FF {
            guard let scalar = UnicodeScalar(value) else { continue }
            #expect(KeyBytes.control(Character(scalar)) != 0x13)
        }
    }

    /// Every combination that a shell or an editor needs can be reached without changing the layout, but Ctrl+S.
    @Test func everyLatinLetterCanBeReached() {
        let reached = Set((0x0430...0x045F).compactMap { UnicodeScalar($0) }.compactMap { CyrillicKeys.latin(Character($0)) })
        #expect(Set("abcdefghijklmnopqrstuvwxyz").subtracting(reached) == ["s"])
    }

    @Test func altWithText() {
        #expect(KeyBytes.text("b", .alt) == [0x1B, 0x62])
        #expect(KeyBytes.text("б", .alt) == [0x1B, 0x62])
        #expect(KeyBytes.text("Б", .alt) == [0x1B, 0x42])
        #expect(KeyBytes.text("c", [.alt, .control]) == [0x1B, 3])
    }

    @Test func plainTextIsLeftAlone() {
        #expect(KeyBytes.text("Здравей 👋🏽") == Array("Здравей 👋🏽".utf8))
        #expect(KeyBytes.text("ab", .control) == [1, 0x62])
        #expect(KeyBytes.text("\n", .alt) == [0x1B, 0x0D])
    }
}

@Suite struct ServerLineTests {
    @Test(arguments: [
        ("ssh root@203.0.113.5 -p 2222", ServerLine(username: "root", host: "203.0.113.5", port: 2222)),
        ("ssh -p 2222 root@203.0.113.5", ServerLine(username: "root", host: "203.0.113.5", port: 2222)),
        ("ssh -p2222 root@203.0.113.5", ServerLine(username: "root", host: "203.0.113.5", port: 2222)),
        ("  $ ssh root@example.org  ", ServerLine(username: "root", host: "example.org")),
        ("sudo ssh -v -i ~/.ssh/id_ed25519 me@example.org uptime -p 5", ServerLine(username: "me", host: "example.org", port: 5)),
        ("ssh -i key.pem ubuntu@ec2-1-2-3-4.compute.amazonaws.com", ServerLine(username: "ubuntu", host: "ec2-1-2-3-4.compute.amazonaws.com")),
        ("ssh example.org -l me", ServerLine(username: "me", host: "example.org")),
        ("ssh -o Port=2200 -o StrictHostKeyChecking=no me@example.org", ServerLine(username: "me", host: "example.org", port: 2200)),
        ("ssh -4Cp 2200 me@example.org", ServerLine(username: "me", host: "example.org", port: 2200)),
        ("ssh root@203.0.113.5 \u{2013}p 2222", ServerLine(username: "root", host: "203.0.113.5", port: 2222)),
        ("ssh://me@example.org:2222/", ServerLine(username: "me", host: "example.org", port: 2222)),
        ("me@example.org:2222", ServerLine(username: "me", host: "example.org", port: 2222)),
        ("203.0.113.5", ServerLine(host: "203.0.113.5")),
        ("203.0.113.5:22", ServerLine(host: "203.0.113.5", port: 22)),
        ("[2001:db8::5]:2222", ServerLine(host: "2001:db8::5", port: 2222)),
        ("ssh root@2001:db8::5", ServerLine(username: "root", host: "2001:db8::5")),
        ("ssh me@corp@example.org", ServerLine(username: "me@corp", host: "example.org")),
        ("SSH root@example.org", ServerLine(username: "root", host: "example.org")),
        ("ssh root@example.org -p 99999", ServerLine(username: "root", host: "example.org")),
        ("ssh root@example.org\nPassword: x", ServerLine(username: "root", host: "example.org")),
    ])
    func reads(_ text: String, _ expected: ServerLine) { #expect(ServerLine(text) == expected) }

    @Test(arguments: ["", " ", "ssh", "ssh -p 22", "http://example.org", "root@", "-", "@", "[", "[]", "[x]:1", "a b;c/", "me@exa mple", "ssh -", "::::%"])
    func nonsense(_ text: String) {
        let line = ServerLine(text)
        if let line { #expect(!line.host.isEmpty) }
        if ["", " ", "ssh", "ssh -p 22", "http://example.org", "root@", "-", "@", "[", "[]", "[x]:1"].contains(text) {
            #expect(line == nil)
        }
    }

    @Test func randomTextNeverCrashes() {
        let pieces = ["ssh", " ", "-p", "-", "@", ":", "[", "]", "//", "ssh://", "22", "a", "ъ", "\n", "%", "=", "-o", "\u{2014}", "👍"]
        for _ in 0..<20_000 {
            _ = ServerLine((0..<Int.random(in: 0...9)).compactMap { _ in pieces.randomElement() }.joined())
        }
    }
}
