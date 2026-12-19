import Foundation
import Security

/// The tokens of the servers the person added, in the Keychain (docs/adr/server/0069): a token is full control of that server, so it is never written to
/// `servers.json` or a log. One generic password per server, the account being the server's id, readable only while the device is unlocked and never synced to
/// another device. The service name is the bundle's, so a development build and a release keep their own. The Mac and the iPhone use this one.
public struct KeychainTokenStore: TokenStore {
    public struct Failure: Error, CustomStringConvertible {
        let status: OSStatus
        public var description: String { (SecCopyErrorMessageString(status, nil) as String?) ?? "Keychain error \(status)" }
    }

    private let service: String

    public init(service: String = (Bundle.main.bundleIdentifier ?? "dev.ashulab.carrier") + ".server-token") { self.service = service }

    private func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: id.uuidString]
    }

    public func token(for id: UUID) -> String? {
        var request = query(id)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func set(_ token: String, for id: UUID) throws {
        let value: [String: Any] = [kSecValueData as String: Data(token.utf8), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        // changed in place, so the token kept is not lost when the Keychain refuses the new one
        var status = SecItemUpdate(query(id) as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query(id).merging(value) { $1 } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    public func remove(_ id: UUID) { SecItemDelete(query(id) as CFDictionary) }
}
