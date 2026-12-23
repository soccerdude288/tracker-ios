// KeychainSessionStore.swift — Keychain persistence for the auth session
// (an authenticated session survives app relaunch; sign-out clears it).
// Stores ONLY the JSON-encoded AuthProfile as a generic password — no
// tokens or credential material exist until the live backend does. The
// service name is injectable so unit tests use a throwaway service and
// clean up after themselves.

import Foundation
import Security

struct KeychainSessionStore {
    /// Keychain service name (kSecAttrService). Production default;
    /// tests inject a unique throwaway.
    var service = "\(Bundle.main.bundleIdentifier ?? "com.example.tracker").auth-session"
    private let account = "session"

    /// The persisted profile, or nil when signed out / undecodable.
    func load() -> AuthProfile? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(AuthProfile.self, from: data)
    }

    /// Persist (insert-or-replace) the signed-in profile.
    func save(_ profile: AuthProfile) {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        // Delete-then-add: simplest insert-or-replace, and the store holds
        // exactly one item per service.
        SecItemDelete(baseQuery as CFDictionary)
        var attributes = baseQuery
        attributes[kSecValueData as String] = data
        // Device-only, available after first unlock — the session is not
        // sensitive enough to block background relaunch restores.
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }

    /// Sign-out: remove the persisted session (idempotent).
    func clear() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
