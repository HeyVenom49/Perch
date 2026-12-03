import Foundation
import Security

/// Minimal generic-password storage in the login Keychain.
enum Keychain {
    static let service = "local.perch.app"

    enum Read: Equatable { case value(String), notFound, failed(OSStatus) }

    /// Writes and reads back; returns false if the Keychain refused (locked, denied).
    @discardableResult
    static func set(_ value: String, for account: String) -> Bool {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service, kSecAttrAccount as String: account]
        if value.isEmpty {
            let st = SecItemDelete(base as CFDictionary)
            return st == errSecSuccess || st == errSecItemNotFound
        }
        let data = Data(value.utf8)
        var st = SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if st == errSecItemNotFound {
            var add = base
            add[kSecValueData as String] = data
            st = SecItemAdd(add as CFDictionary, nil)
        }
        return st == errSecSuccess && read(account) == .value(value)
    }

    static func read(_ account: String) -> Read {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        let st = SecItemCopyMatching(query as CFDictionary, &out)
        if st == errSecItemNotFound { return .notFound }
        guard st == errSecSuccess, let data = out as? Data, let s = String(data: data, encoding: .utf8) else { return .failed(st) }
        return .value(s)
    }
}
