import Foundation
import Security

/// Passwords and private keys. They stay on this phone, are not part of any backup, and can only be read while the
/// phone is unlocked.
enum Keychain {
    enum Kind: String { case password, privateKey }

    struct Failure: Error { let status: OSStatus }

    static func save(_ secret: String, _ kind: Kind, for id: UUID) throws {
        try? delete(kind, for: id)
        var item = query(kind, id)
        item[kSecValueData as String] = Data(secret.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    static func read(_ kind: Kind, for id: UUID) -> String? {
        var item = query(kind, id)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ kind: Kind, for id: UUID) throws {
        let status = SecItemDelete(query(kind, id) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }

    /// The Keychain outlives the app. After a new installation nothing old may be left in it.
    static func deleteEverything() {
        for kind in [Kind.password, .privateKey] {
            let all: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service(kind),
            ]
            SecItemDelete(all as CFDictionary)
        }
    }

    private static func service(_ kind: Kind) -> String { "\(AppInfo.identifier).\(kind.rawValue)" }

    private static func query(_ kind: Kind, _ id: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service(kind),
            kSecAttrAccount as String: id.uuidString,
            kSecAttrSynchronizable as String: false,
        ]
    }
}
