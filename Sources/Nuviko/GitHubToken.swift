import Foundation
import Security

/// A GitHub token of the makers, only with developer access: more questions an hour, and the visits of the repositories.
/// Kept in the keychain of macOS, never in a file or a log.
enum GitHubToken {
    private static let service = "io.github.catelixs.nuviko.dev.github"
    private static var cached: String??

    static var value: String? {
        guard AppInfo.isDeveloper, !AppInfo.isTest else { return nil }
        if let cached { return cached }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        let found = SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess ? (item as? Data).flatMap { String(data: $0, encoding: .utf8) } : nil
        cached = .some(found)
        return found
    }

    /// Nil removes it.
    @discardableResult static func save(_ token: String?) -> Bool {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        SecItemDelete(base as CFDictionary)
        cached = nil
        GitHub.clearCache()
        guard let token = token?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty else { return true }
        var item = base
        item[kSecValueData as String] = Data(token.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}
