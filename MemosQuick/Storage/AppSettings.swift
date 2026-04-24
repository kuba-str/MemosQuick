import SwiftUI
import Security

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let bundleID = "com.memosquick.app"

    @AppStorage("memosServerURL") var memosServerURL: String = ""
    @AppStorage("memoVisibility") var defaultVisibility: String = MemoVisibility.private.rawValue
    @AppStorage("autoTagging") var autoTaggingEnabled: Bool = true
    @AppStorage("aiProvider") var aiProvider: String = "claude"
    @AppStorage("claudeModel") var claudeModel: String = "claude-sonnet-4-6"
    @AppStorage("openAIModel") var openAIModel: String = "gpt-4o-mini"

    static let defaultTaggingPrompt = "Analyze this image and generate 3-7 relevant tags for a note-taking app.\nReturn ONLY a JSON array of lowercase strings, use hyphens for spaces.\nExample: [\"screenshot\", \"ui-design\", \"dark-mode\", \"settings\"]\nTags should describe: content type, main subject, technology/tool if visible.\nNo explanation, just the JSON array."

    var taggingPrompt: String {
        get {
            let stored = UserDefaults.standard.string(forKey: "taggingPrompt") ?? ""
            return stored.isEmpty ? AppSettings.defaultTaggingPrompt : stored
        }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: "taggingPrompt")
        }
    }

    var pinnedTags: [String] {
        get {
            let raw = UserDefaults.standard.string(forKey: "pinnedTagsRaw") ?? ""
            return raw.split(separator: ",").map(String.init).filter { !$0.isEmpty }
        }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue.joined(separator: ","), forKey: "pinnedTagsRaw")
        }
    }

    // Wrażliwe dane przechowywane w Keychain
    var memosAPIToken: String {
        get { KeychainHelper.read(key: "memosAPIToken", service: bundleID) ?? "" }
        set {
            objectWillChange.send()
            KeychainHelper.save(key: "memosAPIToken", value: newValue, service: bundleID)
        }
    }

    var claudeAPIKey: String {
        get { KeychainHelper.read(key: "claudeAPIKey", service: bundleID) ?? "" }
        set {
            objectWillChange.send()
            KeychainHelper.save(key: "claudeAPIKey", value: newValue, service: bundleID)
        }
    }

    var openAIApiKey: String {
        get { KeychainHelper.read(key: "openAIApiKey", service: bundleID) ?? "" }
        set {
            objectWillChange.send()
            KeychainHelper.save(key: "openAIApiKey", value: newValue, service: bundleID)
        }
    }

    var isConfigured: Bool {
        !memosServerURL.isEmpty && !memosAPIToken.isEmpty
    }
}

// MARK: - Keychain Helper

struct KeychainHelper {
    static func save(key: String, value: String, service: String) {
        guard let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecAttrService as String: service,
            kSecValueData as String: data
        ]
        SecItemDelete(query as CFDictionary)
        SecItemAdd(query as CFDictionary, nil)
    }

    static func read(key: String, service: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(key: String, service: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecAttrService as String: service
        ]
        SecItemDelete(query as CFDictionary)
    }
}
