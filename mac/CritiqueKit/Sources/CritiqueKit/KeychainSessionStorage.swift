import Auth
import Foundation
import Security

/// Keeps the Supabase session in the shared Keychain group, so the app and the widget use one session.
/// supabase-swift has a KeychainLocalStorage, but on macOS an access group works only in the
/// data protection keychain (kSecUseDataProtectionKeychain), which that type does not set.
struct KeychainSessionStorage: AuthLocalStorage {
    let accessGroup: String
    let service = "critique.session"

    func store(key: String, value: Data) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: value,
            // The widget must read the session while the screen is locked.
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        var status = SecItemUpdate(query(key) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(key).merging(attributes) { $1 } as CFDictionary, nil)
        }
        try check(status)
    }

    func retrieve(key: String) throws -> Data? {
        var query = query(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return result as? Data
    }

    func remove(key: String) throws {
        let status = SecItemDelete(query(key) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func query(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecAttrAccessGroup as String: accessGroup,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            // The message has only the status code, never the session.
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }
}
