import Foundation
import Security

/// All secrets live in ONE keychain item (a small JSON dictionary), so macOS asks for
/// access only once per build instead of once per secret.
enum Keychain {
    static let service = "it.iu6cws.QSLManager"
    private static let account = "secrets"
    private static var cache: [String: String]?

    private static func baseQuery(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func readItem(_ account: String) -> Data? {
        var q = baseQuery(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private static func load() -> [String: String] {
        if let c = cache { return c }
        var dict: [String: String] = [:]
        if let data = readItem(account),
           let d = try? JSONDecoder().decode([String: String].self, from: data) {
            dict = d
        } else {
            // One-time migration from the old separate items.
            for key in ["qrzApiKey", "qrzPassword", "smtpPassword"] {
                if let data = readItem(key) {
                    dict[key] = String(decoding: data, as: UTF8.self)
                    SecItemDelete(baseQuery(key) as CFDictionary)
                }
            }
            if !dict.isEmpty { save(dict) }
        }
        cache = dict
        return dict
    }

    private static func save(_ dict: [String: String]) {
        cache = dict
        guard let data = try? JSONEncoder().encode(dict) else { return }
        let q = baseQuery(account)
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func get(_ key: String) -> String { load()[key] ?? "" }

    static func set(_ value: String, for key: String) {
        var d = load()
        if d[key] == value { return }
        d[key] = value.isEmpty ? nil : value
        save(d)
    }
}
