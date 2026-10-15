import Foundation
import Security

// Pure Keychain logic - no Godot dependency in this file on purpose,
// so it can be unit-tested / reused however it ends up being wired
// into the Godot iOS export (see ../README.md for that part).
//
// Why Keychain and not UserDefaults/a local file/identifierForVendor:
//   - UserDefaults and any file under the app's sandbox are deleted
//     the moment the app is uninstalled -> reinstall gets a brand new id.
//   - identifierForVendor (what OS.get_unique_id() returns on iOS) is
//     only guaranteed stable while >=1 app from the same vendor stays
//     installed; a lone app being deleted and reinstalled can get a
//     new IDFV.
//   - Keychain items, by default, are NOT deleted when the app is
//     uninstalled (only a full device erase clears them), so a UUID
//     stored here is the same before and after uninstall/reinstall -
//     exactly what a payment flow needs to keep tying purchases back
//     to the right account.
//
// kSecAttrAccessibleAfterFirstUnlock (rather than the "...ThisDeviceOnly"
// variants) is used so the value also survives an encrypted iCloud/iTunes
// device backup+restore onto the SAME device, without requiring the
// device to be unlocked at the moment the app reads it in the background.
enum TCDeviceIdKeychain {

	private static let service = "com.hevin.tileclub.deviceid"
	private static let account = "device_id"

	/// Returns the persisted id, creating (and storing) a new UUID
	/// the very first time this ever runs on the device.
	static func getOrCreateId() -> String {
		if let existing = read() {
			return existing
		}
		let newId = UUID().uuidString
		write(newId)
		return newId
	}

	private static func read() -> String? {
		let query: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: account,
			kSecReturnData as String: true,
			kSecMatchLimit as String: kSecMatchLimitOne,
		]
		var result: AnyObject?
		let status = SecItemCopyMatching(query as CFDictionary, &result)
		guard status == errSecSuccess, let data = result as? Data,
			  let value = String(data: data, encoding: .utf8), !value.isEmpty else {
			return nil
		}
		return value
	}

	@discardableResult
	private static func write(_ value: String) -> Bool {
		let data = Data(value.utf8)
		// Remove any stale item first so this also works if a previous
		// write partially failed.
		let deleteQuery: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: account,
		]
		SecItemDelete(deleteQuery as CFDictionary)

		let addQuery: [String: Any] = [
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: account,
			kSecValueData as String: data,
			kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
		]
		let status = SecItemAdd(addQuery as CFDictionary, nil)
		return status == errSecSuccess
	}
}
