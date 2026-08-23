import Foundation
import Security

enum KeychainReader {
    struct OAuthCredentials: Decodable {
        struct Inner: Decodable {
            let accessToken: String
            let expiresAt: Double?
        }
        let claudeAiOauth: Inner
    }

    static func readAccessToken() -> String? {
        if let token = readFromKeychain() {
            return token
        }
        return readFromCredentialsFile()
    }

    private static func readFromKeychain() -> String? {
        let account = NSUserName()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return parseCredentials(data)
    }

    private static func readFromCredentialsFile() -> String? {
        let path = (NSHomeDirectory() as NSString).appendingPathComponent(".claude/.credentials.json")
        guard let data = FileManager.default.contents(atPath: path) else {
            return nil
        }
        return parseCredentials(data)
    }

    private static func parseCredentials(_ data: Data) -> String? {
        guard let creds = try? JSONDecoder().decode(OAuthCredentials.self, from: data) else {
            return nil
        }
        return creds.claudeAiOauth.accessToken
    }
}
