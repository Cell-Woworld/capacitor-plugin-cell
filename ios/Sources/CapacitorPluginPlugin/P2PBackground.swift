import Foundation
import UIKit
import Security
import Capacitor

// iOS counterpart of Android P2PBackgroundPlugin.java.
// Phase 1 iOS has no foreground-service counterpart (foreground-only order
// taking), so setDriverMode only persists the flag; the flag lives in
// UserDefaults (mirrors Android SharedPreferences) for diagnostics and
// future Phase 2 push-wakeup work.
@objc(P2PBackground)
public class P2PBackground: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "P2PBackground"
    public let jsName = "P2PBackground"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "setDriverMode", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "isDriverMode",  returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getDeviceId",   returnType: CAPPluginReturnPromise),
    ]

    private static let keyDriverMode = "driver_mode"
    private static let keychainService = "com.cell.p2p.deviceid"
    private static let keychainAccount = "device_id"

    @objc func setDriverMode(_ call: CAPPluginCall) {
        let enabled = call.getBool("enabled") ?? false
        UserDefaults.standard.set(enabled, forKey: Self.keyDriverMode)
        print("[P2PBackground] setDriverMode enabled=\(enabled) (no service on iOS)")
        call.resolve()
    }

    @objc func isDriverMode(_ call: CAPPluginCall) {
        let value = UserDefaults.standard.bool(forKey: Self.keyDriverMode)
        call.resolve(["value": value])
    }

    // Persistent device identifier for Relay session device binding.
    // Stored in the Keychain so the value survives app reinstall; seeded from
    // identifierForVendor on first launch.
    @objc func getDeviceId(_ call: CAPPluginCall) {
        if let existing = Self.readKeychain() {
            call.resolve(["value": existing])
            return
        }
        let value = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        Self.writeKeychain(value)
        call.resolve(["value": value])
    }

    private static func readKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty
        else {
            return nil
        }
        return value
    }

    private static func writeKeychain(_ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status != errSecSuccess {
            print("[P2PBackground] Keychain write failed status=\(status)")
        }
    }
}
