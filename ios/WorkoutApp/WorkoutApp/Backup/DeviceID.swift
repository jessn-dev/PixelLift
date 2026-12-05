import Foundation
import os
import Security

/// This iPhone's random device id for "one active phone per account"
/// (JBN-decisions 2026-12-02 and 2026-12-04). Sent on every backup call as
/// `X-Pixellift-Device`; the backend serves only the account's active phone.
///
/// Kept in the Keychain (decision A, 2026-12-04), "this device only", so it
/// survives deleting and reinstalling the app on the same iPhone but never
/// moves to another iPhone through a backup or Quick Start. It is a random
/// UUID: it names no person and no hardware.
nonisolated enum DeviceID {
    static let service = "io.github.jessn-dev.WorkoutApp.device"
    static let account = "device"

    /// The id, made and saved on first use. Falls back to an id for this
    /// launch only if the Keychain refuses, so a call still carries one.
    static let current: String = loadOrCreate()

    static func loadOrCreate(service: String = service, account: String = account) -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        var read = query
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        if SecItemCopyMatching(read as CFDictionary, &out) == errSecSuccess,
           let data = out as? Data, let id = String(data: data, encoding: .utf8),
           UUID(uuidString: id) != nil {
            return id
        }
        let id = UUID().uuidString.lowercased()
        var add = query
        add[kSecValueData as String] = Data(id.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemDelete(query as CFDictionary)
        let status = SecItemAdd(add as CFDictionary, nil)
        if status != errSecSuccess {
            Log.backup.error("device id not saved to the Keychain: status \(status)")
        }
        return id
    }

    /// Removes a saved id (tests only).
    static func delete(service: String, account: String = account) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: service,
                       kSecAttrAccount as String: account] as CFDictionary)
    }
}
