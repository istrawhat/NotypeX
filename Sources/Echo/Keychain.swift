import Foundation
import os
import Security

/// API keys live in the macOS Keychain, never in UserDefaults.
enum Keychain {
    enum Key: String {
        case cloudSTT = "cloud-stt"
        case anthropic = "anthropic"
        case gemini = "gemini"
    }

    private static let service = "app.echo.keys"

    private static func query(_ key: Key) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
        ]
    }

    static func get(_ key: Key) -> String? {
        var query = query(key)
        query[kSecReturnData as String] = true
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8).map(clean), !value.isEmpty
        else { return nil }
        return value
    }

    /// Pasted keys often carry a stray space, newline or quotes, which the API rejects as invalid.
    static func clean(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
    }

    /// Saves (or removes, when empty) a key. Returns false if the Keychain refused, e.g. an entry
    /// left by an older build that this one isn't allowed to change.
    @discardableResult
    static func set(_ value: String, for key: Key) -> Bool {
        let value = clean(value)
        let base = query(key)
        guard !value.isEmpty else {
            let status = SecItemDelete(base as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }

        let data = Data(value.utf8)
        var status = SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = base
            item[kSecValueData as String] = data
            status = SecItemAdd(item as CFDictionary, nil)
        }
        if status != errSecSuccess {
            // Last resort: replace the entry outright.
            SecItemDelete(base as CFDictionary)
            var item = base
            item[kSecValueData as String] = data
            status = SecItemAdd(item as CFDictionary, nil)
        }
        if status != errSecSuccess {
            Log.app.error("Keychain save failed for \(key.rawValue, privacy: .public): \(status)")
        }
        return status == errSecSuccess && get(key) == value
    }
}
