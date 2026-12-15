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

/// Reads `ExpirationDate` from `embedded.mobileprovision` inside the sideloaded `.ipa` bundle (SideStore / iloader)
/// so the user gets a friendly proactive reminder before Apple's 7-day free developer certificate expires.
enum ProvisioningExpiryHelper {
    struct ProvisioningStatus: Equatable {
        let expirationDate: Date
        let daysRemaining: Int
        let hoursRemaining: Int

        var warningBannerText: String? {
            if daysRemaining < 0 || hoursRemaining <= 0 {
                return "Chứng chỉ SideStore đã tới hạn — hãy mở SideStore bấm Refresh trước khi đóng ứng dụng."
            }
            if daysRemaining <= 2 {
                if daysRemaining == 0 {
                    return "Chứng chỉ 7 ngày còn khoảng \(max(1, hoursRemaining)) giờ — hãy mở SideStore bấm Refresh All."
                }
                return "Chứng chỉ 7 ngày còn \(daysRemaining) ngày — nên mở SideStore bấm Refresh All để gia hạn."
            }
            return nil
        }

        var statusSummaryText: String {
            let fmt = DateFormatter()
            fmt.dateFormat = "dd/MM HH:mm"
            if daysRemaining <= 0 {
                return "Còn \(max(0, hoursRemaining)) giờ (hết hạn \(fmt.string(from: expirationDate)))"
            }
            return "Còn \(daysRemaining) ngày (hết hạn \(fmt.string(from: expirationDate)))"
        }
    }

    static func inspectBundleProvisioning() -> ProvisioningStatus? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url),
              let latin = String(data: raw, encoding: .isoLatin1),
              let startRange = latin.range(of: "<plist"),
              let endRange = latin.range(of: "</plist>") else {
            return nil
        }
        let xmlSlice = String(latin[startRange.lowerBound..<endRange.upperBound])
        guard let plistData = xmlSlice.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let expDate = plist["ExpirationDate"] as? Date else {
            return nil
        }
        let secs = expDate.timeIntervalSinceNow
        let hours = Int(floor(secs / 3600.0))
        let days = Int(floor(secs / 86400.0))
        return ProvisioningStatus(expirationDate: expDate, daysRemaining: days, hoursRemaining: hours)
    }
}
