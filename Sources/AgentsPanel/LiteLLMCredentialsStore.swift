import Foundation
import Security

enum LiteLLMCredentialsStore {
    private static let baseURLDefaultsKey = "litellm.baseURL"
    private static let keychainService = "AgentsPanel-litellm"
    private static let keychainAccount = "apiKey"

    static var baseURL: URL? {
        get {
            guard let string = UserDefaults.standard.string(forKey: baseURLDefaultsKey), !string.isEmpty else {
                return nil
            }
            return URL(string: string)
        }
        set {
            UserDefaults.standard.set(newValue?.absoluteString, forKey: baseURLDefaultsKey)
        }
    }

    static var apiKey: String? {
        get { readKeychain() }
        set {
            if let newValue, !newValue.isEmpty {
                writeKeychain(newValue)
            } else {
                deleteKeychain()
            }
        }
    }

    static var isConfigured: Bool {
        baseURL != nil && (apiKey?.isEmpty == false)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: baseURLDefaultsKey)
        deleteKeychain()
    }

    private static func readKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private static func writeKeychain(_ value: String) {
        deleteKeychain()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: Data(value.utf8)
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func deleteKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}
