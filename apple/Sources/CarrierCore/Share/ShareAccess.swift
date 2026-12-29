import Foundation
import Security

/// What the iPhone app leaves for its share sheet, which is a process of its own: the servers it may send to, with their tokens, and whether it has to know the person first.
public struct ShareAccess: Codable, Equatable, Sendable {
    public struct Host: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let url: URL
        public let token: String

        public init(id: UUID, name: String, url: URL, token: String) { (self.id, self.name, self.url, self.token) = (id, name, url, token) }
    }

    public let hosts: [Host]
    /// The app's lock is on: without asking, whoever holds an unlocked phone would see the sessions from any app.
    public let asksPerson: Bool

    public init(hosts: [Host], asksPerson: Bool) { (self.hosts, self.asksPerson) = (hosts, asksPerson) }
}

/// Keeps a `ShareAccess` whole in one Keychain item of a group both processes are in: it holds tokens, so it is never a file. The app's own items stay as they are.
public struct ShareAccessStore: Sendable {
    /// The group with the team's prefix, which only the build knows: it writes it in both `Info.plist`.
    private let group: String?

    public init(bundle: Bundle = .main) { group = bundle.object(forInfoDictionaryKey: "CarrierSharedKeychain") as? String }

    private func query(_ group: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "dev.ashulab.carrier.ios.share", kSecAttrAccount as String: "access", kSecAttrAccessGroup as String: group]
    }

    public func read() -> ShareAccess? {
        guard let group else { return nil }
        var request = query(group)
        request[kSecReturnData as String] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(ShareAccess.self, from: data)
    }

    public func write(_ access: ShareAccess) throws {
        guard let group else { throw KeychainTokenStore.Failure(status: errSecMissingEntitlement) }
        let query = query(group)
        let value: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(access), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query.merging(value) { $1 } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw KeychainTokenStore.Failure(status: status) }
    }
}
