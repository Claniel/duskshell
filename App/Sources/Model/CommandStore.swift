import DuskLogic
import Foundation
import Observation

/// The commands that somebody has saved. They lie in a file on this phone, next to the list of servers, and can only be
/// read while it is unlocked.
@MainActor @Observable
final class CommandStore {
    static let shared = CommandStore()

    private(set) var book = CommandBook()
    @ObservationIgnored private let file: URL

    init() {
        // The store of the servers makes the folder, and empties it for the tests.
        file = ServerStore.shared.folder.appendingPathComponent("commands.json")
        if let data = try? Data(contentsOf: file) { book = CommandBook(file: data) }
    }

    func save(_ command: SavedCommand) {
        guard book.save(command) else { return }
        write()
    }

    func delete(_ command: SavedCommand) {
        book.delete(command.id)
        write()
    }

    private func write() { try? book.file.write(to: file, options: [.atomic, .completeFileProtection]) }
}
