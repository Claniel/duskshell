import Foundation

/// A command that somebody has saved.
public struct SavedCommand: Sendable, Equatable, Hashable, Codable, Identifiable {
    public var id: UUID
    /// May be empty, then the command speaks for itself.
    public var name: String
    public var text: String

    public init(id: UUID = UUID(), name: String = "", text: String) {
        self.id = id
        self.name = name
        self.text = text
    }
}

/// All saved commands, in the order in which they were made. The newest is last.
public struct CommandBook: Sendable, Equatable {
    public private(set) var commands: [SavedCommand]

    public init(_ commands: [SavedCommand] = []) { self.commands = commands }

    /// What a command looks like after typing: no blanks around it, no empty lines at its ends.
    /// nil if nothing is left.
    public static func clean(_ text: String) -> String? {
        let text = text.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// Adds it, or puts it in the place of the one with the same id. Returns false if there is nothing to save.
    @discardableResult
    public mutating func save(_ command: SavedCommand) -> Bool {
        guard let text = Self.clean(command.text) else { return false }
        let clean = SavedCommand(
            id: command.id, name: command.name.trimmingCharacters(in: .whitespacesAndNewlines), text: text)
        if let index = commands.firstIndex(where: { $0.id == command.id }) {
            commands[index] = clean
        } else {
            commands.append(clean)
        }
        return true
    }

    public mutating func delete(_ id: UUID) { commands.removeAll { $0.id == id } }

    // MARK: The file

    public init(file: Data) {
        // One damaged entry must not take the others with it.
        struct Entry: Decodable {
            let command: SavedCommand?
            init(from decoder: any Decoder) throws { command = try? SavedCommand(from: decoder) }
        }
        commands = ((try? JSONDecoder().decode([Entry].self, from: file)) ?? []).compactMap(\.command)
    }

    public var file: Data { (try? JSONEncoder().encode(commands)) ?? Data() }
}

/// The search fields: every word has to be found somewhere, big and small letters are the same.
public enum Search {
    public static func finds(_ query: String, in texts: [String]) -> Bool {
        let all = texts.map(fold)
        return query.split(whereSeparator: \.isWhitespace).map { fold(String($0)) }.allSatisfy { word in
            all.contains { $0.contains(word) }
        }
    }

    private static func fold(_ text: String) -> String {
        // Without the locale of the phone: in Turkish a big I would not be found by a small i.
        text.folding(options: [.caseInsensitive, .widthInsensitive], locale: nil).lowercased()
    }
}

/// The key that types the password of the server.
public enum PasswordQuestion {
    /// Does the line with the cursor ask for a password? Only there it is typed without being seen. Everywhere else it
    /// would stand on the screen and in the history of the shell, so the app asks once more.
    public static func isAsked(in line: String) -> Bool {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = line.last, ":：?>".contains(last) else { return false }
        let small = line.lowercased()
        return words.contains { small.contains($0) }
    }

    private static let words = [
        "password", "passphrase", "passcode", "парола", "пароль", "passwort", "kennwort", "mot de passe", "contraseña",
        "senha", "wachtwoord", "hasło", "heslo", "şifre", "parola", "lösenord", "adgangskode", "jelszó", "lozinka",
        "лозинка", "κωδικός", "salasana", "密码", "密碼", "パスワード", "암호", "비밀번호",
    ]
}
