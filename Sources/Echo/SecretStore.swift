import Foundation
import os

/// API keys, stored in a private file (~/Library/Application Support/Echo/keys.json, readable
/// only by your user account).
///
/// Not the macOS Keychain: without an Apple Developer team ID, the Keychain treats every new
/// build of Echo as a different app and asks for your password after each update.
enum SecretStore {
    enum Key: String {
        case cloudSTT = "cloud-stt"
        case anthropic = "anthropic"
        case gemini = "gemini"
        case elevenlabs = "elevenlabs"
    }

    private static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Echo", isDirectory: true)
    private static let file = directory.appendingPathComponent("keys.json")
    private static let lock = NSLock()

    static func get(_ key: Key) -> String? {
        lock.lock()
        defer { lock.unlock() }
        let value = clean(load()[key.rawValue] ?? "")
        return value.isEmpty ? nil : value
    }

    /// Pasted keys often carry a stray space, newline or quotes, which the API rejects as invalid.
    static func clean(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
    }

    /// Saves (or removes, when empty) a key. Returns false if the file couldn't be written.
    @discardableResult
    static func set(_ value: String, for key: Key) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        var keys = load()
        let value = clean(value)
        guard keys[key.rawValue] != (value.isEmpty ? nil : value) else { return true }
        keys[key.rawValue] = value.isEmpty ? nil : value
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(keys).write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            return true
        } catch {
            Log.app.error("Saving \(key.rawValue, privacy: .public) key failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private static func load() -> [String: String] {
        guard let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }
}
