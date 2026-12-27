import DuskLogic
import Foundation
import Observation
import TerminalCore

struct SavedServer: Codable, Hashable, Identifiable {
    enum Login: Codable, Hashable {
        case password
        case key(UUID)
    }

    var server: Server
    var login: Login = .password
    /// The number of its tile, see `Palette.tiles`. nil in lists of version 0.1.
    var tile: Int?
    /// The app logs in with a key, and the password stays in the Keychain for `sudo`. nil in lists of version 1.0 (1).
    var keepsPassword: Bool?

    var id: UUID { server.id }

    var hasPassword: Bool { login == .password || keepsPassword == true }

    /// What stands in the list. Without a name of its own, a server is called by its address.
    var title: String { server.name.isEmpty ? server.host : server.name }

    /// `root@203.0.113.5:2222`, the port only when it is not the usual one.
    var address: String {
        let host = server.host.contains(":") ? "[\(server.host)]" : server.host
        return "\(server.username)@\(host)" + (server.port == Server.standardPort ? "" : ":\(server.port)")
    }
}

/// A key for logging in. The secret half lies in the Keychain under the same id.
struct SavedKey: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// The line for `authorized_keys`.
    var publicLine: String
    /// Made by "Use a key instead of the password" for this server.
    var madeFor: UUID?
}

/// The servers, the public halves of the keys and the fingerprints. No secret is in these files.
@MainActor @Observable
final class ServerStore {
    static let shared = ServerStore()

    private(set) var servers: [SavedServer] = []
    private(set) var keys: [SavedKey] = []
    @ObservationIgnored let knownHosts: KnownHostsFile

    @ObservationIgnored let folder: URL
    private var serversFile: URL { folder.appendingPathComponent("servers.json") }
    private var keysFile: URL { folder.appendingPathComponent("keys.json") }

    init() {
        folder = URL.applicationSupportDirectory.appendingPathComponent("Servers", isDirectory: true)
        let isFirstStart = !FileManager.default.fileExists(atPath: folder.path)
        if AppInfo.isTested, ProcessInfo.processInfo.arguments.contains("-empty") {
            try? FileManager.default.removeItem(at: folder)
            Keychain.deleteEverything()
            if let name = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: name) }
        } else if isFirstStart {
            Keychain.deleteEverything()
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        knownHosts = KnownHostsFile(url: folder.appendingPathComponent("known_hosts"))
        servers = Self.read([SavedServer].self, serversFile) ?? []
        keys = Self.read([SavedKey].self, keysFile) ?? []
        giveTiles()
        #if DEBUG
            if AppInfo.isTested, ProcessInfo.processInfo.arguments.contains("-sample") { servers = Self.sample }
            if AppInfo.isTested, ProcessInfo.processInfo.arguments.contains("-many") { servers = Self.sample + Self.more }
            giveTiles()
        #endif
    }

    private func giveTiles() {
        for index in servers.indices where servers[index].tile == nil {
            servers[index].tile = Tiles.next(taken: servers.compactMap(\.tile))
        }
    }

    #if DEBUG
        /// For the pictures of the App Store. The addresses are the ones that are reserved for examples.
        private static let sample = [
            SavedServer(server: Server(name: "Web", host: "203.0.113.5", username: "root", keepWorkRunning: true)),
            SavedServer(server: Server(name: "Games", host: "198.51.100.24", port: 2222, username: "ina")),
            SavedServer(server: Server(name: "Home", host: "home.example.org", username: "ina")),
        ]
        /// Enough for the search field.
        private static let more = [
            SavedServer(server: Server(name: "Database", host: "db.example.net", username: "postgres")),
            SavedServer(server: Server(name: "", host: "192.0.2.77", username: "root")),
            SavedServer(server: Server(name: "Mail", host: "mail.example.org", port: 2200, username: "ina")),
        ]
    #endif

    // MARK: Servers

    func server(_ id: UUID) -> SavedServer? { servers.first { $0.id == id } }

    /// `password` is nil when it has not been changed.
    func save(_ server: SavedServer, password: String?) throws {
        var server = server
        let sameLogin = servers.filter {
            $0.id != server.id && $0.server.host.lowercased() == server.server.host.lowercased()
                && $0.server.port == server.server.port && $0.server.username == server.server.username
        }
        server.server.sessionName = SessionNames.free(server.server.sessionName, taken: Set(sameLogin.map(\.server.sessionName)))
        if server.login == .password {
            server.keepsPassword = nil
            if let password { try Keychain.save(password, .password, for: server.id) }
        } else if server.keepsPassword != true {
            try Keychain.delete(.password, for: server.id)
        }
        if let index = servers.firstIndex(where: { $0.id == server.id }) {
            servers[index] = server
        } else {
            server.tile = Tiles.next(taken: servers.compactMap(\.tile))
            servers.append(server)
        }
        write(servers, serversFile)
    }

    func delete(_ server: SavedServer) {
        try? Keychain.delete(.password, for: server.id)
        servers.removeAll { $0.id == server.id }
        write(servers, serversFile)
        let stillUsed = servers.contains { $0.server.host == server.server.host && $0.server.port == server.server.port }
        if !stillUsed {
            Task { await knownHosts.forget(host: server.server.host, port: server.server.port) }
        }
    }

    func move(from source: IndexSet, to destination: Int) {
        servers.move(fromOffsets: source, toOffset: destination)
        write(servers, serversFile)
    }

    // MARK: Keys

    func add(_ key: SavedKey, secret: String) throws {
        try Keychain.save(secret, .privateKey, for: key.id)
        keys.append(key)
        write(keys, keysFile)
    }

    func delete(_ key: SavedKey) {
        try? Keychain.delete(.privateKey, for: key.id)
        keys.removeAll { $0.id == key.id }
        write(keys, keysFile)
    }

    func usesKey(_ key: SavedKey) -> [SavedServer] { servers.filter { $0.login == .key(key.id) } }

    // MARK: Files

    private static func read<Value: Decodable>(_ type: Value.Type, _ url: URL) -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func write(_ value: some Encodable, _ url: URL) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}
