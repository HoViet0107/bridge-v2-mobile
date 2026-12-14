import Foundation
import Security

enum KeychainHelper {
    private static let service = "com.bridgev2.mobile.tailscale-sync"
    private static let endpointAccount = "paired_endpoint_v1"

    @discardableResult
    static func saveEndpoint(_ config: PairedEndpointConfig) -> OSStatus {
        guard let data = try? JSONEncoder().encode(config) else { return errSecParam }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: endpointAccount
        ]
        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(addQuery as CFDictionary, nil)
    }

    static func loadEndpoint() -> PairedEndpointConfig? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: endpointAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let decoded = try? JSONDecoder().decode(PairedEndpointConfig.self, from: data) else {
            return nil
        }
        return decoded
    }

    static func deleteEndpoint() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: endpointAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// Non-blocking atomic disk cache for instant `0ms` cold-open rendering on iPhone 13 before Tailscale reconnect completes.
actor LocalSnapshotCache {
    static let shared = LocalSnapshotCache()

    private let cacheURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let sub = dir.appendingPathComponent("BridgeMobileCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        return sub.appendingPathComponent("latest_sync_state_v1.json")
    }()

    func loadCached() -> MobileSyncStateDto? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? JSONDecoder().decode(MobileSyncStateDto.self, from: data)
    }

    func persist(_ state: MobileSyncStateDto) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: cacheURL, options: [.atomic])
    }

    func clear() {
        try? FileManager.default.removeItem(at: cacheURL)
    }
}
