import Foundation
import Network
import SwiftUI
import UIKit

/// Production-hardened bidirectional sync engine for iPhone 13 (`Stage 4A + Stage 4B` Mobile Parity):
/// 1. `0ms` UI-thread blocking: all network & JSON decode work runs on background tasks.
/// 2. `60fps` (`16ms`) frame coalescer: bursts of `seq_id` catch-up events or token deltas coalesce into 1 `@Published` UI frame update.
/// 3. `< 16ms` immediate button busy-lock (`busyActionKeys`) with `ResetOnDefer` cleanup, `client_action_id` UUID deduplication, and instant `⏹ Hủy` cancellation.
/// 4. Instant reconnect + `last_seq_id` lossless catch-up on `scenePhase == .active` or Wi-Fi <-> 5G handoff.
@MainActor
final class MobileSyncStore: ObservableObject {
    enum ConnectionBadgeState: Equatable {
        case unpaired
        case connecting
        case connected(latencyMs: Int)
        case reconnecting(reason: String)
    }

    // Navigation & UI Selection
    @Published var selectedTab: Int = 0                 // 0: Tương tác, 1: Quy trình, 2: Đặc vụ, 3: Thành phẩm, 4: Cài đặt
    @Published var selectedChannel: String = "group" // "group" | "codex" | "hydrogen" | "neon" | "carbon" | "flexible" | "agent6"
    @Published var selectedAgentSlotId: String = "neon"
    // V3.1 Decision 2.1: Default chat mode is always "exchange" (Trao đổi); direct subagent call removed.
    @Published var chatMode: String = "exchange"
    @Published var surveyTarget: String = "auto"
    @Published var askCodexForPlan: Bool = false
    @Published var viewedWorkflowId: String = ""
    @Published var revisionConflictMessage: String = ""

    func resetConversationToExchangeMode() {
        chatMode = "exchange"
        askCodexForPlan = false
    }
    @Published var showPairingSheet: Bool = false
    @Published var showProjectSelectorSheet: Bool = false
    @Published var showNotificationCenterSheet: Bool = false
    let notificationCenter = NotificationCenterStore()

    // Authoritative Synchronized State
    @Published private(set) var endpoint: PairedEndpointConfig?
    @Published private(set) var state: MobileSyncStateDto
    @Published private(set) var lastSeqId: UInt64 = 0
    @Published private(set) var serverBootId: String = ""
    @Published private(set) var connectionBadge: ConnectionBadgeState = .unpaired
    @Published private(set) var provisioningStatus: ProvisioningExpiryHelper.ProvisioningStatus?

    // Universal `< 16ms` Busy-Lock & Toast Feedback
    @Published private(set) var busyActionKeys: Set<String> = []
    @Published var toastMessage: String?
    @Published var toastTone: String = "blue"
    @Published var toastTargetPage: Int = -1
    @Published var toastTargetSlot: Int = -1
    @Published var toastTargetTaskId: String = ""
    @Published var toastTargetPlanUid: String = ""
    @Published var pendingFocusTaskId: String = ""
    @Published var pendingFocusTaskSeq: Int = 0
    @Published var pendingFocusPlanUid: String = ""
    @Published var pendingFocusPlanSeq: Int = 0
    @Published var pendingPlanFocusAwaitingSync: Bool = false
    @Published var pendingPlanFocusSyncCompletedSeq: Int = 0
    @Published var copiedMessageUid: String?
    @Published var scopeFlowcardErrors: [String: String] = [:]

    // Per-Channel Draft Preservation (Never leaks drafts across channels!)
    private var draftsByChannel: [String: String] = [:]
    // Preserved idempotent command IDs across lost-ACK / network retries
    private var pendingRetryActionIds: [String: String] = [:]
    private var lastCommitRequestIds: [String: String] = [:]

    var isConnectedToPc: Bool {
        if case .connected = connectionBadge { return true }
        return false
    }

    // WebSocket + 60fps Frame Coalescing + Exponential Backoff + Network Path Monitor Internals
    private var wsTask: URLSessionWebSocketTask?
    private var wsLoopTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var activeCommandTasks: [String: Task<Void, Never>] = [:]
    private var pendingCoalescedState: MobileSyncStateDto?
    private var pendingCoalescedSeq: UInt64 = 0
    private var coalesceFlushScheduled: Bool = false
    private var toastDismissTask: Task<Void, Never>?
    private var reconnectAttempt: Int = 0
    private var pathMonitor: NWPathMonitor?
    private let pathMonitorQueue = DispatchQueue(label: "com.bridgev2.mobile.nwpath")
    private var lastSatisfiedInterfaceSummary: String = ""
    @Published var expandedFullMessages: [String: (body: String, translatedVi: String)] = [:]
    @Published var loadingFullMessageUids: Set<String> = []
    @Published var expandedFullTurnReports: [String: (report: String, translatedVi: String, prompt: String)] = [:]
    @Published var loadingFullTurnIds: Set<String> = []
    private var lastDiscoveryPollAt: Date = .distantPast
    private var isDeltaCatchUpInFlight: Bool = false
    private var attachmentImageCache: [String: UIImage] = [:]

    private let urlSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 25
        cfg.timeoutIntervalForResource = 60
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    init() {
        let cachedEndpoint = KeychainHelper.loadEndpoint()
        self.endpoint = cachedEndpoint
        self.state = .empty
        self.lastSeqId = 0
        self.serverBootId = cachedEndpoint?.serverBootId ?? ""
        self.connectionBadge = cachedEndpoint == nil ? .unpaired : .connecting
        self.provisioningStatus = ProvisioningExpiryHelper.inspectBundleProvisioning()

        // Non-blocking background disk cache hydration (`M-AUD-12` — 0ms `@MainActor` startup stall!)
        Task.detached(priority: .userInitiated) { [weak self] in
            if let cachedState = await LocalSnapshotCache.shared.loadCached() {
                await MainActor.run {
                    guard let self, self.lastSeqId == 0 else { return }
                    self.state = cachedState
                    self.lastSeqId = cachedState.seq_id
                    if self.serverBootId.isEmpty && !cachedState.server_boot_id.isEmpty {
                        self.serverBootId = cachedState.server_boot_id
                    }
                }
            }
        }

        startNetworkPathMonitor()
        if cachedEndpoint != nil {
            connectAndCatchUp()
        }
    }

    private func startNetworkPathMonitor() {
        let monitor = NWPathMonitor()
        self.pathMonitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            let summary = path.availableInterfaces.map { "\($0.type):\($0.name)" }.joined(separator: ",")
            Task { @MainActor [weak self] in
                guard let self, self.endpoint != nil else { return }
                let wasEmpty = self.lastSatisfiedInterfaceSummary.isEmpty
                let changed = !wasEmpty && self.lastSatisfiedInterfaceSummary != summary
                self.lastSatisfiedInterfaceSummary = summary
                if wasEmpty && (self.wsTask != nil || self.isDeltaCatchUpInFlight) {
                    return
                }
                if changed || self.wsTask == nil || self.wsTask?.state != .running {
                    self.reconnectAttempt = 0
                    await self.fetchDeltaCatchUp()
                    if self.wsTask == nil || self.wsTask?.state != .running {
                        self.startWebSocketStream()
                    }
                }
            }
        }
        monitor.start(queue: pathMonitorQueue)
    }

    // MARK: - Per-Channel Draft Isolation

    func draft(for channel: String) -> String {
        draftsByChannel[channel] ?? ""
    }

    func setDraft(_ text: String, for channel: String) {
        if text.isEmpty {
            draftsByChannel.removeValue(forKey: channel)
        } else {
            draftsByChannel[channel] = text
        }
    }

    func isActionBusy(_ key: String) -> Bool {
        busyActionKeys.contains(key)
    }

    // MARK: - Deep Link Handler (`bridgemobile://pair?...` & `bridgemobile://open?...`)

    func handleIncomingURL(_ url: URL) {
        let raw = url.absoluteString
        if let pairPayload = PairingQRPayload.parse(from: raw) {
            showPairingSheet = true
            Task {
                await pairWithPC(
                    host: pairPayload.host,
                    port: pairPayload.port,
                    pin: pairPayload.pin,
                    nonce: pairPayload.nonce,
                    scheme: pairPayload.scheme,
                    mode: pairPayload.mode,
                    tunnelKey: pairPayload.tunnelKey
                )
            }
            return
        }

        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              comps.scheme?.lowercased() == "bridgemobile" else {
            return
        }
        let params = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).compactMap { item -> (String, String)? in
            guard let v = item.value else { return nil }
            return (item.name.lowercased(), v)
        })
        if let pageStr = params["page"], let pageIdx = Int(pageStr), (0...4).contains(pageIdx) {
            selectedTab = pageIdx
        }
        if let slotStr = params["slot"], let slotIdx = Int(slotStr) {
            let ids = ["codex", "hydrogen", "neon", "carbon", "flexible", "agent6", "neon_orchestrator", "carbon_orchestrator"]
            if (0..<ids.count).contains(slotIdx) {
                selectedChannel = ids[slotIdx]
                selectedAgentSlotId = ids[slotIdx]
            } else if slotIdx == -1 && selectedTab == 0 {
                selectedChannel = "group"
            }
        }
        if let taskId = params["task"], !taskId.isEmpty {
            navigateToWorkflowStep(taskId)
        } else if let planUid = params["plan"], !planUid.isEmpty {
            navigateToPlanCard(planUid, awaitSync: true)
        }
        connectAndCatchUp()
    }

    // MARK: - ScenePhase Foreground Resume (`< 150ms` `last_seq_id` Catch-Up)

    func onSceneBecameActive() {
        provisioningStatus = ProvisioningExpiryHelper.inspectBundleProvisioning()
        guard endpoint != nil else { return }
        reconnectAttempt = 0
        Task {
            await fetchDeltaCatchUp()
            if wsTask == nil || wsTask?.state != .running {
                startWebSocketStream()
            }
        }
    }

    func onSceneEnteredBackground() {
        // Cleanly close socket before iOS suspends the process so Windows PC sees clean disconnect
        stopWebSocketStream()
    }

    // MARK: - Cloudflare Tunnel Auth Headers & Silent Auto-Discovery

    private func applyAuthHeaders(
        _ req: inout URLRequest,
        endpoint ep: PairedEndpointConfig,
        includeBearer: Bool = true
    ) {
        if includeBearer && !ep.token.isEmpty {
            req.setValue("Bearer \(ep.token)", forHTTPHeaderField: "Authorization")
        }
        if !ep.tunnelKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            req.setValue(ep.tunnelKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-Bridge-Tunnel-Key")
        }
    }

    private func isCloudflareHtmlOrGatewayError(statusCode: Int, response: URLResponse?, data: Data) -> Bool {
        if statusCode == 530 || statusCode == 502 || statusCode == 503 || statusCode == 521 || statusCode == 522 {
            return true
        }
        if let http = response as? HTTPURLResponse {
            let ct = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
            if ct.contains("text/html") && !data.isEmpty {
                return true
            }
            if let finalHost = http.url?.host?.lowercased(), finalHost.contains("cloudflareaccess.com") {
                return true
            }
        }
        return false
    }

    @discardableResult
    func refreshCloudflareEndpointFromDiscoveryIfNeeded(force: Bool = false) async -> Bool {
        guard let ep = endpoint, ep.isCloudflare else { return false }
        let discServer = (ep.discoveryServer.isEmpty ? ep.ntfyServer : ep.discoveryServer)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let discTopic = ep.discoveryTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        let tk = ep.tunnelKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !discServer.isEmpty, !discTopic.isEmpty, tk.count >= 16 else { return false }
        if !force && Date().timeIntervalSince(lastDiscoveryPollAt) < 15.0 {
            return false
        }
        lastDiscoveryPollAt = Date()
        guard let url = URL(string: "\(discServer)/\(discTopic)/json?poll=1&since=24h") else { return false }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        do {
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return false
            }
            let text = String(decoding: data, as: UTF8.self)
            var newest: DiscoveredTunnelEndpoint?
            for line in text.split(whereSeparator: \.isNewline) {
                guard let lineData = String(line).data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                      let msg = obj["message"] as? String,
                      msg.hasPrefix("BTUN1.") else {
                    continue
                }
                if let rec = TunnelDiscoveryCrypto.decryptDiscoveryRecord(tunnelKey: tk, envelope: msg) {
                    if let cur = newest {
                        if rec.ts >= cur.ts { newest = rec }
                    } else {
                        newest = rec
                    }
                }
            }
            guard let best = newest else { return false }
            let changed = best.host.lowercased() != ep.host.lowercased()
                || ep.scheme.lowercased() != "https"
                || ep.port != 443
            if changed {
                var updated = ep
                updated.host = best.host
                updated.scheme = best.scheme.isEmpty ? "https" : best.scheme
                updated.port = best.port > 0 ? best.port : 443
                updated.mode = "cloudflare"
                let _ = KeychainHelper.saveEndpoint(updated)
                self.endpoint = updated
                return true
            }
        } catch {
            return false
        }
        return false
    }

    // MARK: - Pairing & Unpairing

    func pairWithPC(
        host: String,
        port: Int,
        pin: String,
        nonce: String = "",
        scheme: String = "http",
        mode: String = "tailscale",
        tunnelKey: String = ""
    ) async {
        let busyKey = "pair_pc"
        guard !busyActionKeys.contains(busyKey) else { return }
        busyActionKeys.insert(busyKey)
        defer { busyActionKeys.remove(busyKey) }

        var rawHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedScheme = scheme.lowercased()
        var resolvedMode = mode.lowercased()
        var resolvedPort = port
        var resolvedPin = pin.replacingOccurrences(of: "-", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedNonce = nonce.trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedTunnelKey = tunnelKey.trimmingCharacters(in: .whitespacesAndNewlines)

        // Support pasting full `bridgemobile://pair?...` URI directly into manual field
        if let parsed = PairingQRPayload.parse(from: rawHost) {
            rawHost = parsed.host
            resolvedPort = parsed.port
            resolvedScheme = parsed.scheme
            resolvedMode = parsed.mode
            if resolvedPin.isEmpty { resolvedPin = parsed.pin }
            if resolvedNonce.isEmpty { resolvedNonce = parsed.nonce }
            if resolvedTunnelKey.isEmpty { resolvedTunnelKey = parsed.tunnelKey }
        } else if rawHost.lowercased().hasPrefix("https://") {
            resolvedScheme = "https"
            rawHost = String(rawHost.dropFirst("https://".count))
                .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            if let slash = rawHost.firstIndex(of: "/") {
                rawHost = String(rawHost[..<slash])
            }
            if resolvedPort == 47821 || resolvedPort <= 0 { resolvedPort = 443 }
            if rawHost.lowercased().hasSuffix(".trycloudflare.com") {
                resolvedMode = "cloudflare"
            }
        } else if rawHost.lowercased().hasPrefix("http://") {
            resolvedScheme = "http"
            rawHost = String(rawHost.dropFirst("http://".count))
                .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            if let slash = rawHost.firstIndex(of: "/") {
                rawHost = String(rawHost[..<slash])
            }
        } else if rawHost.lowercased().hasSuffix(".trycloudflare.com") {
            resolvedScheme = "https"
            resolvedMode = "cloudflare"
            resolvedPort = 443
        }

        guard !rawHost.isEmpty, resolvedPin.count == 6 else {
            showToast("Vui lòng nhập đúng địa chỉ PC (Cloudflare HTTPS hoặc IP Tailscale) và mã PIN 6 chữ số.", tone: "amber")
            return
        }

        let basePairURL: String = (resolvedScheme == "https" && (resolvedPort == 443 || resolvedPort <= 0))
            ? "https://\(rawHost)/api/v1/pair"
            : "\(resolvedScheme)://\(rawHost):\(resolvedPort)/api/v1/pair"
        guard let url = URL(string: basePairURL) else {
            showToast("Địa chỉ máy chủ hoặc cổng không hợp lệ.", tone: "red")
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !resolvedTunnelKey.isEmpty {
            req.setValue(resolvedTunnelKey, forHTTPHeaderField: "X-Bridge-Tunnel-Key")
        }
        let deviceName = UIDevice.current.name
        let bodyObj: [String: String] = [
            "nonce": resolvedNonce,
            "pin": resolvedPin,
            "device_name": deviceName
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: bodyObj)

        let started = Date()
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await urlSession.data(for: req)
        } catch let urlErr as URLError {
            if urlErr.code == .appTransportSecurityRequiresSecureConnection {
                showToast("Lỗi ATS (HTTP bị chặn trên iOS): kiểm tra NSAppTransportSecurity trong Info.plist.", tone: "red")
            } else {
                showToast("Không kết nối được \(rawHost) (URLError \(urlErr.code.rawValue)). Kiểm tra Bridge PC & Tunnel/Tailscale.", tone: "red")
            }
            return
        } catch {
            showToast("Không kết nối được PC (\(rawHost)): \(error.localizedDescription)", tone: "red")
            return
        }

        let latency = max(1, Int(Date().timeIntervalSince(started) * 1000))
        guard let http = resp as? HTTPURLResponse else {
            showToast("Không nhận được phản hồi HTTP từ máy chủ PC.", tone: "red")
            return
        }
        if isCloudflareHtmlOrGatewayError(statusCode: http.statusCode, response: resp, data: data) {
            showToast("Cloudflare Tunnel tạm ngắt hoặc sai X-Bridge-Tunnel-Key (HTTP \(http.statusCode)). Thử tạo mã QR mới trên PC.", tone: "red")
            return
        }

        // 1. Decode pairing handshake ONLY (separated from `state` so state schema issues never lose a valid token)
        let handshake: PairHandshakeDto
        do {
            handshake = try JSONDecoder().decode(PairHandshakeDto.self, from: data)
        } catch {
            if http.statusCode != 200 {
                showToast("Ghép đôi thất bại (HTTP \(http.statusCode)). Kiểm tra mã PIN hoặc khóa Tunnel.", tone: "red")
            } else {
                showToast("Lỗi giải mã phản hồi ghép đôi: \(describeDecodingError(error))", tone: "red")
            }
            return
        }

        guard http.statusCode == 200, handshake.ok, let token = handshake.token, !token.isEmpty else {
            let reason = handshake.message ?? handshake.error ?? "Mã PIN hết hạn hoặc không đúng."
            showToast("HTTP \(http.statusCode): \(reason)", tone: "red")
            return
        }

        // 2. Persist paired session to Keychain — NEVER overwrite Cloudflare HTTPS port 443 with internal 47821!
        let useCloudflare = resolvedMode == "cloudflare"
            || resolvedScheme == "https"
            || handshake.public_scheme?.lowercased() == "https"
            || rawHost.lowercased().hasSuffix(".trycloudflare.com")
        let serverTs = handshake.tailscale_ip?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let serverIsUsableRemote = !serverTs.isEmpty && serverTs != "127.0.0.1" && serverTs.lowercased() != "localhost"
        let clientIsUsableRemote = !rawHost.isEmpty && rawHost != "127.0.0.1" && rawHost.lowercased() != "localhost"
        let finalHost: String
        let finalPort: Int
        let finalScheme: String
        let finalMode: String
        if useCloudflare {
            finalMode = "cloudflare"
            finalScheme = "https"
            if let pubHost = handshake.public_host?.trimmingCharacters(in: .whitespacesAndNewlines),
               !pubHost.isEmpty,
               rawHost == "127.0.0.1" || rawHost.lowercased() == "localhost" {
                finalHost = pubHost
            } else {
                finalHost = rawHost
            }
            finalPort = 443
        } else {
            finalMode = "tailscale"
            finalScheme = "http"
            if clientIsUsableRemote {
                finalHost = rawHost
            } else if serverIsUsableRemote {
                finalHost = serverTs
            } else {
                finalHost = rawHost
            }
            finalPort = handshake.port ?? resolvedPort
        }
        let finalTunnelKey = (handshake.tunnel_key?.isEmpty == false ? handshake.tunnel_key! : resolvedTunnelKey)
        let finalDiscTopic = handshake.discovery_topic ?? ""
        let finalDiscServer = handshake.discovery_server ?? handshake.ntfy_server ?? "https://ntfy.sh"
        let cfg = PairedEndpointConfig(
            host: finalHost,
            port: finalPort,
            token: token,
            deviceId: handshake.device_id ?? UUID().uuidString,
            pcName: handshake.pc_name ?? "Windows PC",
            ntfyServer: handshake.ntfy_server ?? "https://ntfy.sh",
            ntfyTopic: handshake.ntfy_topic ?? "",
            serverBootId: handshake.server_boot_id,
            mode: finalMode,
            scheme: finalScheme,
            tunnelKey: finalTunnelKey,
            discoveryTopic: finalDiscTopic,
            discoveryServer: finalDiscServer
        )
        let kcStatus = KeychainHelper.saveEndpoint(cfg)
        guard kcStatus == errSecSuccess else {
            showToast("Lỗi lưu Keychain (OSStatus \(kcStatus)). Không thể lưu phiên ghép đôi.", tone: "red")
            return
        }

        self.endpoint = cfg
        self.reconnectAttempt = 0
        self.resetSeqTrackingForFreshBoot(newBootId: handshake.server_boot_id)
        Haptics.notifySuccess()
        showPairingSheet = false

        // 3. Decode initial `state` separately; if it fails, report key/type and recover via `/api/v1/sync`
        let modeBadge = useCloudflare ? "Cloudflare Tunnel (không cần VPN)" : "Tailscale"
        do {
            let wrapped = try JSONDecoder().decode(PairStateWrapperDto.self, from: data)
            if let initialState = wrapped.state {
                let accepted = enqueueCoalescedState(
                    initialState,
                    seqId: handshake.seq_id ?? initialState.seq_id,
                    serverBootId: handshake.server_boot_id ?? initialState.server_boot_id,
                    forceAccept: true
                )
                if accepted {
                    self.connectionBadge = .connected(latencyMs: latency)
                }
                showToast("Đã ghép đôi bảo mật với \(cfg.pcName) qua \(modeBadge)!", tone: "green")
            } else {
                showToast("Đã ghép đôi với \(cfg.pcName). Đang đồng bộ trạng thái ban đầu...", tone: "blue")
                await fetchDeltaCatchUp(forceFull: true)
            }
        } catch {
            showToast("Đã lưu phiên ghép đôi, nhưng lỗi giải mã state (\(describeDecodingError(error))). Đang đồng bộ lại qua /sync...", tone: "amber")
            await fetchDeltaCatchUp(forceFull: true)
        }

        startWebSocketStream()
    }

    func revokeAndUnpairDevice() {
        guard let ep = endpoint else {
            unpairLocalDevice()
            return
        }
        let busyKey = "revoke_self"
        guard !busyActionKeys.contains(busyKey) else { return }
        busyActionKeys.insert(busyKey)

        Task { @MainActor [weak self] in
            defer { self?.busyActionKeys.remove(busyKey) }
            if let url = URL(string: "\(ep.httpBaseURL)/api/v1/command") {
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.timeoutInterval = 3.0
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                self?.applyAuthHeaders(&req, endpoint: ep)
                let cmd = CommandRequestDto(
                    client_action_id: UUID().uuidString,
                    action: "revoke_self_device",
                    payload: [:]
                )
                req.httpBody = try? JSONEncoder().encode(cmd)
                _ = try? await self?.urlSession.data(for: req)
            }
            self?.unpairLocalDevice()
        }
    }

    func unpairLocalDevice() {
        stopWebSocketStream()
        KeychainHelper.deleteEndpoint()
        endpoint = nil
        connectionBadge = .unpaired
        lastSeqId = 0
        pendingCoalescedSeq = 0
        pendingCoalescedState = nil
        serverBootId = ""
        reconnectAttempt = 0
        state = .empty
        Task { await LocalSnapshotCache.shared.clear() }
        showToast("Đã ngắt ghép đôi thiết bị iPhone này.", tone: "amber")
    }

    private func resetSeqTrackingForFreshBoot(newBootId: String?) {
        lastSeqId = 0
        pendingCoalescedSeq = 0
        pendingCoalescedState = nil
        if let bid = newBootId, !bid.isEmpty {
            serverBootId = bid
            if var ep = endpoint, ep.serverBootId != bid {
                ep.serverBootId = bid
                endpoint = ep
                KeychainHelper.saveEndpoint(ep)
            }
        }
    }

    // MARK: - Connection, Catch-Up, Pull-to-Refresh & RFC 6455 WebSocket Loop

    func connectAndCatchUp() {
        guard endpoint != nil else {
            connectionBadge = .unpaired
            return
        }
        reconnectAttempt = 0
        Task {
            await fetchDeltaCatchUp()
            startWebSocketStream()
        }
    }

    /// Invoked by `.refreshable` pull-to-refresh on all 5 tabs and tapping the top `● PC · seq #...` pill.
    /// Forces a clean authoritative `since_seq=0&force=1` full snapshot fetch from the Windows PC and heals WebSocket if needed.
    func forceFullRefresh() async {
        guard endpoint != nil else {
            showPairingSheet = true
            return
        }
        reconnectAttempt = 0
        await fetchDeltaCatchUp(forceFull: true)
        if wsTask == nil || wsTask?.state != .running {
            startWebSocketStream()
        }
    }

    func fetchDeltaCatchUp(forceFull: Bool = false, isDiscoveryRetry: Bool = false, resetBackoffOnSuccess: Bool = true) async {
        guard let ep = endpoint else { return }
        if !forceFull && !isDiscoveryRetry {
            guard !isDeltaCatchUpInFlight else { return }
            isDeltaCatchUpInFlight = true
        }
        defer {
            if !forceFull && !isDiscoveryRetry {
                isDeltaCatchUpInFlight = false
            }
        }
        let querySeq: UInt64 = forceFull ? 0 : lastSeqId
        let encodedBoot = serverBootId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let forceFlag = forceFull ? "&force=1" : ""
        guard let url = URL(string: "\(ep.httpBaseURL)/api/v1/sync?since_seq=\(querySeq)&boot_id=\(encodedBoot)\(forceFlag)") else {
            return
        }
        var req = URLRequest(url: url)
        applyAuthHeaders(&req, endpoint: ep)

        do {
            let t0 = Date()
            let (data, resp) = try await urlSession.data(for: req)
            let latency = max(1, Int(Date().timeIntervalSince(t0) * 1000))
            if let http = resp as? HTTPURLResponse {
                if http.statusCode == 401 {
                    pendingPlanFocusAwaitingSync = false
                    pendingFocusPlanUid = ""
                    unpairLocalDevice()
                    showToast("Phiên ghép đôi đã bị thu hồi từ máy tính PC. Vui lòng quét lại QR.", tone: "red")
                    return
                }
                if !isDiscoveryRetry && ep.isCloudflare
                    && (isCloudflareHtmlOrGatewayError(statusCode: http.statusCode, response: resp, data: data) || http.statusCode == 404) {
                    if await refreshCloudflareEndpointFromDiscoveryIfNeeded() {
                        await fetchDeltaCatchUp(forceFull: forceFull, isDiscoveryRetry: true, resetBackoffOnSuccess: resetBackoffOnSuccess)
                        return
                    }
                }
                guard http.statusCode == 200 else {
                    if pendingPlanFocusAwaitingSync {
                        pendingPlanFocusAwaitingSync = false
                        pendingFocusPlanUid = ""
                        showToast("Không đồng bộ được với PC (HTTP \(http.statusCode)) để mở thẻ kế hoạch.", tone: "amber")
                    }
                    return
                }
            }
            let decoded = try await Task.detached(priority: .userInitiated) {
                try JSONDecoder().decode(SyncEnvelopeDto.self, from: data)
            }.value

            let incomingBoot = decoded.server_boot_id ?? decoded.state?.server_boot_id ?? ""
            let bootChanged = !incomingBoot.isEmpty && !serverBootId.isEmpty && incomingBoot != serverBootId
            let shouldForceAccept = forceFull
                || (decoded.full_resync == true)
                || bootChanged
                || pendingPlanFocusAwaitingSync
                || (decoded.seq_id < lastSeqId && decoded.state != nil)

            var stateAccepted = false
            if let newState = decoded.state {
                stateAccepted = enqueueCoalescedState(
                    newState,
                    seqId: decoded.seq_id,
                    serverBootId: incomingBoot,
                    forceAccept: shouldForceAccept
                )
            } else if decoded.up_to_date == true {
                if !incomingBoot.isEmpty && serverBootId != incomingBoot {
                    resetSeqTrackingForFreshBoot(newBootId: incomingBoot)
                }
                if decoded.seq_id >= lastSeqId {
                    lastSeqId = decoded.seq_id
                    stateAccepted = true
                }
            }

            if stateAccepted {
                if resetBackoffOnSuccess {
                    reconnectAttempt = 0
                }
                connectionBadge = .connected(latencyMs: latency)
                if pendingPlanFocusAwaitingSync {
                    pendingPlanFocusAwaitingSync = false
                    pendingPlanFocusSyncCompletedSeq &+= 1
                }
            } else if !forceFull {
                // Defensive recovery: if an envelope was neither up_to_date nor accepted, immediately request full resync!
                await fetchDeltaCatchUp(forceFull: true, resetBackoffOnSuccess: resetBackoffOnSuccess)
            } else if pendingPlanFocusAwaitingSync {
                pendingPlanFocusAwaitingSync = false
                pendingPlanFocusSyncCompletedSeq &+= 1
            }
        } catch let decErr as DecodingError {
            connectionBadge = .reconnecting(reason: "Lỗi giải mã dữ liệu đồng bộ")
            if pendingPlanFocusAwaitingSync {
                pendingPlanFocusAwaitingSync = false
                pendingFocusPlanUid = ""
            }
            showToast("Lỗi giải mã /sync: \(describeDecodingError(decErr))", tone: "amber")
        } catch let urlErr as URLError {
            if case .unpaired = connectionBadge { return }
            if !isDiscoveryRetry && ep.isCloudflare {
                if await refreshCloudflareEndpointFromDiscoveryIfNeeded() {
                    await fetchDeltaCatchUp(forceFull: forceFull, isDiscoveryRetry: true, resetBackoffOnSuccess: resetBackoffOnSuccess)
                    return
                }
            }
            let reasonText: String
            if urlErr.code == .appTransportSecurityRequiresSecureConnection {
                reasonText = "Lỗi ATS (HTTP bị chặn)"
            } else if ep.isCloudflare {
                reasonText = "Đang nối lại Cloudflare Tunnel (URLError \(urlErr.code.rawValue))..."
            } else {
                reasonText = "Đang nối lại Tailscale (URLError \(urlErr.code.rawValue))..."
            }
            connectionBadge = .reconnecting(reason: reasonText)
            if pendingPlanFocusAwaitingSync {
                pendingPlanFocusAwaitingSync = false
                pendingFocusPlanUid = ""
                showToast("Không đồng bộ được với PC để mở thẻ kế hoạch: \(reasonText)", tone: "amber")
            }
        } catch {
            if case .unpaired = connectionBadge { return }
            connectionBadge = .reconnecting(reason: "Đang nối lại Tailscale...")
            if pendingPlanFocusAwaitingSync {
                pendingPlanFocusAwaitingSync = false
                pendingFocusPlanUid = ""
                showToast("Không đồng bộ được với PC để mở thẻ kế hoạch — kiểm tra kết nối Tailscale.", tone: "amber")
            }
        }
    }

    private func nextReconnectDelayNanoseconds() -> UInt64 {
        let scheduleMs: [UInt64] = [1_200, 2_400, 5_000, 10_000]
        let idx = min(reconnectAttempt, scheduleMs.count - 1)
        reconnectAttempt = min(reconnectAttempt + 1, scheduleMs.count)
        let baseMs = scheduleMs[idx]
        let jitterMs = UInt64(Int.random(in: 0...350))
        return (baseMs + jitterMs) * 1_000_000
    }

    private func startWebSocketStream() {
        stopWebSocketStream()
        guard let ep = endpoint else { return }
        let encodedToken = ep.token.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ep.token
        let encodedBoot = serverBootId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        guard let wsURL = URL(string: "\(ep.wsBaseURL)/api/v1/ws?token=\(encodedToken)&since_seq=\(lastSeqId)&boot_id=\(encodedBoot)") else {
            return
        }
        var req = URLRequest(url: wsURL)
        applyAuthHeaders(&req, endpoint: ep)

        let task = urlSession.webSocketTask(with: req)
        // Lift Apple's default 1 MB WebSocket frame limit so heavy workflow catch-ups never drop with EMSGSIZE.
        task.maximumMessageSize = 32 * 1024 * 1024
        self.wsTask = task
        task.resume()

        wsLoopTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let msg = try await task.receive()
                    let rawData: Data?
                    switch msg {
                    case .string(let text):
                        rawData = text.data(using: .utf8)
                    case .data(let d):
                        rawData = d
                    @unknown default:
                        rawData = nil
                    }
                    if let data = rawData {
                        if let env = try? await Task.detached(priority: .userInitiated, operation: {
                            try JSONDecoder().decode(SyncEnvelopeDto.self, from: data)
                        }).value {
                            self.reconnectAttempt = 0
                            self.handleIncomingEnvelope(env)
                        }
                    }
                } catch {
                    if Task.isCancelled { break }
                    self.connectionBadge = .reconnecting(reason: "Đang tự kết nối lại...")
                    let delayNs = self.nextReconnectDelayNanoseconds()
                    try? await Task.sleep(nanoseconds: delayNs)
                    if !Task.isCancelled && self.endpoint != nil {
                        await self.fetchDeltaCatchUp(resetBackoffOnSuccess: false)
                        self.startWebSocketStream()
                    }
                    break
                }
            }
        }

        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if Task.isCancelled { break }
                let t0 = Date()
                self?.wsTask?.sendPing { err in
                    guard err == nil else { return }
                    let ms = max(1, Int(Date().timeIntervalSince(t0) * 1000))
                    Task { @MainActor in
                        guard let self, self.lastSeqId > 0 else { return }
                        self.connectionBadge = .connected(latencyMs: ms)
                    }
                }
            }
        }
    }

    private func stopWebSocketStream() {
        wsLoopTask?.cancel()
        wsLoopTask = nil
        pingTask?.cancel()
        pingTask = nil
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsTask = nil
    }

    private func handleIncomingEnvelope(_ env: SyncEnvelopeDto) {
        let incomingBoot = env.server_boot_id ?? env.state?.server_boot_id ?? ""
        let bootChanged = !incomingBoot.isEmpty && !serverBootId.isEmpty && incomingBoot != serverBootId
        let shouldForce = (env.full_resync == true) || bootChanged
        if !shouldForce && env.seq_id <= lastSeqId && env.seq_id != 0 {
            return
        }

        let baselineSeq: UInt64 = shouldForce ? 0 : lastSeqId
        if let events = env.events, !events.isEmpty {
            let effectiveSettings = env.state?.settings ?? state.settings
            notificationCenter.ingest(
                events: events,
                baselineSeq: baselineSeq,
                latestState: env.state,
                masterEnabled: effectiveSettings.notifications_enabled,
                soundEnabled: effectiveSettings.sound_notifications_enabled,
                activeTab: selectedTab,
                activeChannel: selectedChannel,
                viewedWorkflowId: viewedWorkflowId
            )
        } else if let st = env.state {
            notificationCenter.reconcile(against: st)
        }
        if let newState = env.state {
            if enqueueCoalescedState(newState, seqId: env.seq_id, serverBootId: incomingBoot, forceAccept: shouldForce) {
                if case .connected = connectionBadge {
                    // keep current latency badge
                } else {
                    connectionBadge = .connected(latencyMs: 12)
                }
            }
        } else if env.up_to_date == true {
            if !incomingBoot.isEmpty && serverBootId != incomingBoot {
                resetSeqTrackingForFreshBoot(newBootId: incomingBoot)
            }
            if env.seq_id >= lastSeqId {
                lastSeqId = env.seq_id
            }
            if case .connected = connectionBadge {
            } else {
                connectionBadge = .connected(latencyMs: 12)
            }
        }
    }

    // MARK: - Stage 4B + M3 60fps (`16ms`) Frame Coalescer with PC Restart Boot-ID Immunity

    private func mergeIncomingDomainRevisions(
        _ incoming: [String: UInt64]?,
        domain: String? = nil,
        currentRevision: UInt64? = nil
    ) {
        if let incoming {
            for (dom, rev) in incoming {
                let merged = max(self.state.domain_revisions[dom] ?? 0, rev)
                self.state.domain_revisions[dom] = merged
                if var pend = self.pendingCoalescedState {
                    pend.domain_revisions[dom] = max(pend.domain_revisions[dom] ?? 0, merged)
                    self.pendingCoalescedState = pend
                }
            }
        }
        if let dom = domain, !dom.isEmpty, let rev = currentRevision {
            let merged = max(self.state.domain_revisions[dom] ?? 0, rev)
            self.state.domain_revisions[dom] = merged
            if var pend = self.pendingCoalescedState {
                pend.domain_revisions[dom] = max(pend.domain_revisions[dom] ?? 0, merged)
                self.pendingCoalescedState = pend
            }
        }
    }

    @discardableResult
    private func enqueueCoalescedState(
        _ newState: MobileSyncStateDto,
        seqId: UInt64,
        serverBootId incomingBootId: String? = nil,
        forceAccept: Bool = false
    ) -> Bool {
        let resolvedBoot = (incomingBootId?.isEmpty == false) ? incomingBootId! : newState.server_boot_id
        let bootChanged = !resolvedBoot.isEmpty && !self.serverBootId.isEmpty && resolvedBoot != self.serverBootId

        if bootChanged {
            resetSeqTrackingForFreshBoot(newBootId: resolvedBoot.isEmpty ? nil : resolvedBoot)
        } else if !resolvedBoot.isEmpty && self.serverBootId.isEmpty {
            self.serverBootId = resolvedBoot
            if var ep = self.endpoint {
                ep.serverBootId = resolvedBoot
                self.endpoint = ep
                KeychainHelper.saveEndpoint(ep)
            }
        }

        let targetSeq = max(seqId, newState.seq_id)
        // V3.1 RC2 stale-overwrite protection: NEVER let an older snapshot overwrite a newer one,
        // even when `forceAccept == true` (only a real `serverBootId` change resets sequence tracking!).
        if !bootChanged {
            if targetSeq < self.lastSeqId || (!forceAccept && (targetSeq < pendingCoalescedSeq || seqId < lastSeqId)) {
                return false
            }
            for (dom, curRev) in self.state.domain_revisions {
                if let incomingRev = newState.domain_revisions[dom], incomingRev < curRev {
                    return false
                }
            }
        }

        pendingCoalescedState = newState
        pendingCoalescedSeq = max(pendingCoalescedSeq, targetSeq)

        if forceAccept || bootChanged {
            // Apply immediately on `@MainActor` for monotonic Read-Your-Writes (e.g. Approve Plan -> switch tab)
            self.state = newState
            self.lastSeqId = max(self.lastSeqId, targetSeq)
            self.pendingCoalescedState = nil
            mirrorEndpointMetadata(from: newState, bootId: resolvedBoot)
            Task { await LocalSnapshotCache.shared.persist(newState) }
            return true
        }

        guard !coalesceFlushScheduled else { return true }
        coalesceFlushScheduled = true

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 16_000_000) // ~60fps coalescing window
            guard let self else { return }
            self.coalesceFlushScheduled = false
            if let latest = self.pendingCoalescedState {
                self.pendingCoalescedState = nil
                self.state = latest
                self.lastSeqId = max(self.lastSeqId, self.pendingCoalescedSeq)
                self.notificationCenter.reconcile(against: latest)
                self.mirrorEndpointMetadata(from: latest, bootId: latest.server_boot_id)
                Task { await LocalSnapshotCache.shared.persist(latest) }
            }
        }
        return true
    }

    private func mirrorEndpointMetadata(from latest: MobileSyncStateDto, bootId: String) {
        guard var ep = self.endpoint else { return }
        var changed = false
        if !latest.settings.mobile_ntfy_topic.isEmpty && ep.ntfyTopic != latest.settings.mobile_ntfy_topic {
            ep.ntfyTopic = latest.settings.mobile_ntfy_topic
            ep.ntfyServer = latest.settings.mobile_ntfy_server
            changed = true
        }
        if !bootId.isEmpty && ep.serverBootId != bootId {
            ep.serverBootId = bootId
            changed = true
        }
        if changed {
            self.endpoint = ep
            KeychainHelper.saveEndpoint(ep)
        }
    }

    // MARK: - Universal `< 16ms` Busy-Locked Command Dispatcher + Cancellation

    func dispatchCommand(
        busyKey: String,
        action: String,
        payload: [String: JSONValue] = [:],
        successToast: String? = nil,
        onError: ((String) -> Void)? = nil,
        onResponse: ((CommandResponseDto) -> Void)? = nil
    ) {
        dispatchCommandInternal(
            busyKey: busyKey,
            action: action,
            payload: payload,
            successToast: successToast,
            isConflictRetry: false,
            onError: onError,
            onResponse: onResponse
        )
    }

    private func dispatchCommandInternal(
        busyKey: String,
        action: String,
        payload: [String: JSONValue],
        successToast: String?,
        isConflictRetry: Bool,
        onError: ((String) -> Void)?,
        onResponse: ((CommandResponseDto) -> Void)?
    ) {
        guard let ep = endpoint else {
            showPairingSheet = true
            showToast("Chưa ghép đôi với máy tính PC. Hãy quét mã QR trước.", tone: "amber")
            return
        }
        guard !busyActionKeys.contains(busyKey) else { return }

        // Latch `< 16ms` busy state immediately on `@MainActor` + preserve `client_action_id` across lost-ACK retries
        busyActionKeys.insert(busyKey)
        let actionId = pendingRetryActionIds[busyKey] ?? UUID().uuidString
        pendingRetryActionIds[busyKey] = actionId

        let v31Domain: String = {
            if case .string(let d)? = payload["domain"], !d.isEmpty { return d }
            switch action {
            case "send_message": return "chat"
            case "vcp_local_commit", "v31_prepare_commit_candidate", "v31_select_candidate_hunks",
                 "v31_create_commit_candidate", "v31_approve_commit_candidate", "v31_execute_luna_commit",
                 "v31_reconcile_commit": return "commit"
            case "decide_scope_expansion", "approve_task_write", "request_write_approval",
                 "request_scope_expansion", "reconcile_ownership", "v31_grant_decision",
                 "v31_decide_permission_request", "v31_revoke_grant", "v31_reconcile_lock",
                 "decide_approval": return "grants"
            case "v31_run_quality_check": return "quality"
            case "sync_bridge_docs", "ensure_bridge_gitignore": return "artifacts"
            default: return "workflow"
            }
        }()
        let isReadOnly = [
            "read_artifact_detail", "list_workspace_files", "v31_ask_codex_step",
            "v31_recheck_step", "v31_analyze_rca",
            "v31_set_device_view", "test_mobile_push"
        ].contains(action)
        // Section 14: When offline, block unsafe state-mutating writes so stale data never triggers conflicts!
        if !isConnectedToPc && !isReadOnly {
            busyActionKeys.remove(busyKey)
            showToast("Mất kết nối với Bridge PC — dữ liệu có thể đã cũ, tạm khóa thao tác ghi an toàn.", tone: "amber")
            return
        }
        let expectedRev: UInt64? = isReadOnly ? nil : state.domain_revisions[v31Domain]

        var bgTaskId: UIBackgroundTaskIdentifier = .invalid
        bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "BridgeCommand-\(action)") {
            if bgTaskId != .invalid {
                UIApplication.shared.endBackgroundTask(bgTaskId)
                bgTaskId = .invalid
            }
        }

        let task = Task { @MainActor [weak self] in
            var handedOffToRetry = false
            defer {
                if !handedOffToRetry {
                    self?.busyActionKeys.remove(busyKey)
                    self?.activeCommandTasks.removeValue(forKey: busyKey)
                }
                if bgTaskId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                    bgTaskId = .invalid
                }
            }
            guard let self, let url = URL(string: "\(ep.httpBaseURL)/api/v1/command") else { return }

            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = [
                "approve_plan",
                "streamlined_luna_commit",
                "streamlined_apply_gitignore",
                "streamlined_start_step",
                "vcp_local_commit"
            ].contains(action) ? 30 : 15
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            self.applyAuthHeaders(&req, endpoint: ep)

            let cmd = CommandRequestDto(
                client_action_id: actionId,
                action: action,
                payload: payload,
                domain: isReadOnly ? nil : v31Domain,
                expected_revision: expectedRev
            )
            req.httpBody = try? JSONEncoder().encode(cmd)

            do {
                let t0 = Date()
                let (data, resp) = try await self.urlSession.data(for: req)
                let latency = max(1, Int(Date().timeIntervalSince(t0) * 1000))
                if Task.isCancelled { return }
                let statusCode = (resp as? HTTPURLResponse)?.statusCode ?? 200
                if statusCode == 401 {
                    self.pendingRetryActionIds.removeValue(forKey: busyKey)
                    self.unpairLocalDevice()
                    self.showToast("Thiết bị đã bị thu hồi quyền truy cập từ PC.", tone: "red")
                    return
                }
                if self.isCloudflareHtmlOrGatewayError(statusCode: statusCode, response: resp, data: data)
                    || (ep.isCloudflare && statusCode == 404) {
                    if !isConflictRetry && ep.isCloudflare {
                        let refreshed = await self.refreshCloudflareEndpointFromDiscoveryIfNeeded()
                        if refreshed {
                            handedOffToRetry = true
                            self.busyActionKeys.remove(busyKey)
                            self.activeCommandTasks.removeValue(forKey: busyKey)
                            self.dispatchCommandInternal(
                                busyKey: busyKey,
                                action: action,
                                payload: payload,
                                successToast: successToast,
                                isConflictRetry: true,
                                onError: onError,
                                onResponse: onResponse
                            )
                            return
                        }
                    }
                    let errMsg = "Cloudflare Tunnel tạm ngắt hoặc sai khóa (HTTP \(statusCode)). Hãy mở PC và thử lại."
                    Haptics.notifyWarning()
                    self.showToast(errMsg, tone: "red")
                    onError?(errMsg)
                    return
                }
                let decoded = try await Task.detached(priority: .userInitiated) {
                    try JSONDecoder().decode(CommandResponseDto.self, from: data)
                }.value

                // Terminal server response arrived -> clear retry key
                self.pendingRetryActionIds.removeValue(forKey: busyKey)

                if statusCode == 409 || decoded.data?["code"] == .string("REVISION_CONFLICT") || decoded.data?["error_code"] == .string("REVISION_CONFLICT") {
                    let conflictRev: UInt64? = {
                        guard let v = decoded.data?["current_revision"] else { return nil }
                        switch v {
                        case .int(let i) where i >= 0: return UInt64(i)
                        case .double(let d) where d >= 0: return UInt64(d)
                        case .string(let s): return UInt64(s)
                        default: return nil
                        }
                    }()
                    let conflictDom: String? = {
                        guard case .string(let s)? = decoded.data?["domain"] else { return v31Domain }
                        return s
                    }()
                    self.mergeIncomingDomainRevisions(
                        decoded.state?.domain_revisions,
                        domain: conflictDom,
                        currentRevision: conflictRev
                    )
                    if let updatedState = decoded.state {
                        _ = self.enqueueCoalescedState(
                            updatedState,
                            seqId: decoded.seq_id ?? updatedState.seq_id,
                            serverBootId: decoded.server_boot_id ?? updatedState.server_boot_id,
                            forceAccept: true
                        )
                    }
                    let retryableActions: Set<String> = [
                        "streamlined_luna_commit",
                        "streamlined_apply_gitignore",
                        "streamlined_dismiss_commit",
                        "streamlined_start_step",
                        "run_primary_step",
                        "step_next_orchestration",
                        "pause_orchestration",
                        "resume_orchestration",
                        "select_task",
                        "select_project",
                        "set_execution_mode",
                        "sync_bridge_docs",
                        "ensure_bridge_gitignore"
                    ]
                    if !isConflictRetry && retryableActions.contains(action) {
                        handedOffToRetry = true
                        self.busyActionKeys.remove(busyKey)
                        self.activeCommandTasks.removeValue(forKey: busyKey)
                        self.dispatchCommandInternal(
                            busyKey: busyKey,
                            action: action,
                            payload: payload,
                            successToast: successToast,
                            isConflictRetry: true,
                            onError: onError,
                            onResponse: onResponse
                        )
                        return
                    }
                    let msg = decoded.error ?? decoded.message ?? "Xung đột phiên bản dữ liệu — vui lòng tải lại trước khi thao tác tiếp."
                    self.revisionConflictMessage = msg
                    Haptics.notifyWarning()
                    self.showToast(msg, tone: "amber")
                    onError?(msg)
                    return
                }

                if decoded.ok {
                    self.revisionConflictMessage = ""
                    if let updatedState = decoded.state {
                        self.mergeIncomingDomainRevisions(updatedState.domain_revisions)
                        let accepted = self.enqueueCoalescedState(
                            updatedState,
                            seqId: decoded.seq_id ?? updatedState.seq_id,
                            serverBootId: decoded.server_boot_id ?? updatedState.server_boot_id,
                            forceAccept: true
                        )
                        if accepted {
                            self.connectionBadge = .connected(latencyMs: latency)
                        }
                    } else {
                        await self.fetchDeltaCatchUp()
                    }
                    if let toast = successToast ?? decoded.message, !toast.isEmpty {
                        self.showToast(toast, tone: "green")
                    }
                    onResponse?(decoded)
                } else {
                    if let updatedState = decoded.state {
                        self.mergeIncomingDomainRevisions(updatedState.domain_revisions)
                        let accepted = self.enqueueCoalescedState(
                            updatedState,
                            seqId: decoded.seq_id ?? updatedState.seq_id,
                            serverBootId: decoded.server_boot_id ?? updatedState.server_boot_id,
                            forceAccept: true
                        )
                        if accepted {
                            self.connectionBadge = .connected(latencyMs: latency)
                        }
                    }
                    Haptics.notifyWarning()
                    let errMsg = decoded.error ?? decoded.message ?? "Thao tác không thành công."
                    self.showToast(errMsg, tone: "red")
                    onError?(errMsg)
                }
            } catch let decErr as DecodingError {
                if !Task.isCancelled {
                    Haptics.notifyWarning()
                    let errMsg = "Lỗi giải mã phản hồi lệnh: \(describeDecodingError(decErr))"
                    self.showToast(errMsg, tone: "red")
                    onError?(errMsg)
                }
            } catch let urlErr as URLError {
                if !Task.isCancelled {
                    if !isConflictRetry && ep.isCloudflare {
                        let refreshed = await self.refreshCloudflareEndpointFromDiscoveryIfNeeded()
                        if refreshed {
                            handedOffToRetry = true
                            self.busyActionKeys.remove(busyKey)
                            self.activeCommandTasks.removeValue(forKey: busyKey)
                            self.dispatchCommandInternal(
                                busyKey: busyKey,
                                action: action,
                                payload: payload,
                                successToast: successToast,
                                isConflictRetry: true,
                                onError: onError,
                                onResponse: onResponse
                            )
                            return
                        }
                    }
                    Haptics.notifyWarning()
                    let errMsg = urlErr.code == .appTransportSecurityRequiresSecureConnection
                        ? "Lỗi ATS khi gửi lệnh tới PC."
                        : (ep.isCloudflare
                            ? "Lỗi mạng Cloudflare Tunnel tới PC (URLError \(urlErr.code.rawValue))."
                            : "Lỗi mạng Tailscale tới PC (URLError \(urlErr.code.rawValue)).")
                    self.showToast(errMsg, tone: "red")
                    onError?(errMsg)
                }
            } catch {
                if !Task.isCancelled {
                    Haptics.notifyWarning()
                    let errMsg = "Lỗi kết nối Tailscale tới PC: \(error.localizedDescription)"
                    self.showToast(errMsg, tone: "red")
                    onError?(errMsg)
                }
            }
        }
        activeCommandTasks[busyKey] = task
    }

    // MARK: - Flowcard Scope Expansion Commands (DA3 Approve/Reject + Workspace Picker + Explicit 1-Turn Repair)

    func listWorkspaceFiles(
        taskId: String,
        query: String = "",
        limit: Int = 80,
        onError: ((String) -> Void)? = nil,
        onResult: @escaping ([String], Int) -> Void
    ) {
        dispatchCommand(
            busyKey: "ws_files_\(taskId)",
            action: "list_workspace_files",
            payload: [
                "task_id": .string(taskId),
                "query": .string(query),
                "limit": .int(limit)
            ],
            successToast: "",
            onError: onError,
            onResponse: { resp in
                if let obj = resp.data {
                    var files: [String] = []
                    if case .array(let arr) = obj["files"] {
                        files = arr.compactMap { v in
                            if case .string(let s) = v { return s }
                            return nil
                        }
                    }
                    var total = files.count
                    if case .int(let t) = obj["total"] {
                        total = t
                    }
                    onResult(files, total)
                } else {
                    onResult([], 0)
                }
            }
        )
    }

    func requestScopeExpansion(
        taskId: String,
        addPaths: [String],
        reason: String,
        source: String = "workspace_picker",
        proposerLabel: String? = nil,
        summary: String? = nil,
        evidenceExcerpt: String? = nil,
        scoreBadge: String? = nil,
        onError: ((String) -> Void)? = nil,
        onSuccess: ((String) -> Void)? = nil
    ) {
        let jsonPaths = addPaths.map { JSONValue.string($0) }
        var payload: [String: JSONValue] = [
            "task_id": .string(taskId),
            "add_paths": .array(jsonPaths),
            "reason": .string(reason),
            "source": .string(source)
        ]
        if let p = proposerLabel, !p.isEmpty { payload["proposer_label"] = .string(p) }
        if let s = summary, !s.isEmpty { payload["summary"] = .string(s) }
        if let e = evidenceExcerpt, !e.isEmpty { payload["evidence_excerpt"] = .string(e) }
        if let b = scoreBadge, !b.isEmpty { payload["score_badge"] = .string(b) }
        dispatchCommand(
            busyKey: "scope_req_\(taskId)",
            action: "request_scope_expansion",
            payload: payload,
            onError: { err in
                self.scopeFlowcardErrors[taskId] = err
                onError?(err)
            },
            onResponse: { resp in
                self.scopeFlowcardErrors.removeValue(forKey: taskId)
                var apId = ""
                if let obj = resp.data, case .string(let id) = obj["approval_id"] {
                    apId = id
                }
                onSuccess?(apId)
            }
        )
    }

    func decideScopeExpansion(
        taskId: String = "",
        approvalId: String,
        approve: Bool,
        expectedBasePaths: [String],
        selectedAddPaths: [String]? = nil,
        reconfirmedAfterDrift: Bool = false,
        note: String = "",
        onError: ((String) -> Void)? = nil,
        onSuccess: (() -> Void)? = nil
    ) {
        let jsonBase = expectedBasePaths.map { JSONValue.string($0) }
        var payload: [String: JSONValue] = [
            "approval_id": .string(approvalId),
            "decision": .string(approve ? "approve" : "reject"),
            "expected_base_paths": .array(jsonBase),
            "reconfirmed_after_drift": .bool(reconfirmedAfterDrift),
            "note": .string(note)
        ]
        if let sel = selectedAddPaths, !sel.isEmpty {
            payload["selected_add_paths"] = .array(sel.map { JSONValue.string($0) })
        }
        dispatchCommand(
            busyKey: "scope_dec_\(approvalId)",
            action: "decide_scope_expansion",
            payload: payload,
            onError: { err in
                if !taskId.isEmpty {
                    self.scopeFlowcardErrors[taskId] = err
                }
                onError?(err)
            },
            onResponse: { _ in
                if !taskId.isEmpty {
                    self.scopeFlowcardErrors.removeValue(forKey: taskId)
                }
                onSuccess?()
            }
        )
    }

    func runRepairStepAfterScope(
        taskId: String,
        approvalId: String,
        onError: ((String) -> Void)? = nil,
        onSuccess: (() -> Void)? = nil
    ) {
        dispatchCommand(
            busyKey: "scope_run_\(taskId)",
            action: "run_repair_step_after_scope",
            payload: [
                "task_id": .string(taskId),
                "approval_id": .string(approvalId)
            ],
            onError: { err in
                self.scopeFlowcardErrors[taskId] = err
                onError?(err)
            },
            onResponse: { _ in
                self.scopeFlowcardErrors.removeValue(forKey: taskId)
                onSuccess?()
            }
        )
    }

    /// Cancels a locally tracked busy operation AND sends authoritative cancel command to PC so Ready state restores cleanly.
    func cancelLocalAndRemote(busyKey: String, remoteCancelAction: String, payload: [String: JSONValue] = [:]) {
        activeCommandTasks[busyKey]?.cancel()
        activeCommandTasks.removeValue(forKey: busyKey)
        busyActionKeys.remove(busyKey)
        dispatchCommand(
            busyKey: "cancel_\(busyKey)",
            action: remoteCancelAction,
            payload: payload
        )
    }

    // MARK: - Clipboard & Toast Helpers

    func copyToClipboard(_ text: String, messageUid: String? = nil) {
        UIPasteboard.general.string = text
        Haptics.notifySuccess()
        if let uid = messageUid {
            copiedMessageUid = uid
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                if self.copiedMessageUid == uid {
                    self.copiedMessageUid = nil
                }
            }
        } else {
            showToast("Đã sao chép vào bộ nhớ tạm.", tone: "green")
        }
    }

    func showToast(
        _ message: String,
        tone: String = "blue",
        targetPage: Int = -1,
        targetSlot: Int = -1,
        targetTaskId: String = "",
        targetPlanUid: String = ""
    ) {
        toastDismissTask?.cancel()
        toastTone = tone
        toastTargetPage = targetPage
        toastTargetSlot = targetSlot
        toastTargetTaskId = targetTaskId
        toastTargetPlanUid = targetPlanUid
        withAnimation(.easeInOut(duration: 0.18)) {
            toastMessage = message
        }
        let secs = UInt64(max(2, min(15, state.settings.toast_duration_secs)))
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: secs * 1_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                self?.toastMessage = nil
            }
        }
    }

    /// Navigation-only helper to focus a specific Workflow step locally (V3.1: never mutates PC active task selection).
    func navigateToWorkflowStep(_ taskId: String) {
        let trimmed = taskId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        pendingFocusTaskId = trimmed
        pendingFocusTaskSeq &+= 1
        viewedWorkflowId = trimmed
        selectedTab = 1
    }

    /// Navigation-only helper to jump from a Flowcard to the dedicated Orchestrator read-only channel history.
    func navigateToOrchestratorHistory(slotId: String) {
        let clean = slotId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let target = clean.isEmpty ? "carbon_orchestrator" : clean
        selectedChannel = target
        selectedTab = 0
    }

    /// Approves (full or partial), requests more info, or denies a structured Flowcard permission request.
    func decideV31PermissionRequest(
        requestId: String,
        decision: String,
        ttlMinutes: Int = 30,
        selectedFiles: [String]? = nil,
        moreInfoNote: String? = nil
    ) {
        var payload: [String: JSONValue] = [
            "domain": .string("grants"),
            "request_id": .string(requestId),
            "decision": .string(decision),
            "ttl_minutes": .int(ttlMinutes)
        ]
        if let files = selectedFiles {
            payload["selected_files"] = .array(files.map { .string($0) })
        }
        if let note = moreInfoNote, !note.isEmpty {
            payload["more_info_note"] = .string(note)
        }
        dispatchCommand(
            busyKey: "v31_perm_\(requestId)",
            action: "v31_decide_permission_request",
            payload: payload
        )
    }

    func diagnoseV31Blocker(workflowId: String, stepId: String = "step-active") {
        dispatchCommand(
            busyKey: "v31_diag_\(workflowId)",
            action: "v31_diagnose_propose",
            payload: [
                "workflow_id": .string(workflowId),
                "step_id": .string(stepId)
            ]
        )
    }

    func selectV31ProductDecision(proposalId: String, optionId: String) {
        dispatchCommand(
            busyKey: "v31_prod_\(proposalId)",
            action: "v31_select_product_decision",
            payload: [
                "proposal_id": .string(proposalId),
                "option_id": .string(optionId)
            ]
        )
    }

    func acceptV31Proposal(proposalId: String) {
        dispatchCommand(
            busyKey: "v31_prop_\(proposalId)",
            action: "v31_accept_proposal",
            payload: ["proposal_id": .string(proposalId)]
        )
    }

    func runV31QualityCheck(scope: String, workflowId: String, stepId: String = "") {
        dispatchCommand(
            busyKey: "v31_qc_\(scope)_\(workflowId)",
            action: "v31_run_quality_check",
            payload: [
                "domain": .string("quality"),
                "workflow_id": .string(workflowId),
                "step_id": .string(stepId),
                "scope": .string(scope),
                "scope_target": .string(workflowId)
            ]
        )
    }

    func executeV31LunaCommit(candidate: V31CommitCandidateDto, planVersion: Int) {
        let reqId = lastCommitRequestIds[candidate.candidate_id] ?? UUID().uuidString
        lastCommitRequestIds[candidate.candidate_id] = reqId
        dispatchCommand(
            busyKey: "v31_exec_commit",
            action: "v31_execute_luna_commit",
            payload: [
                "candidate_id": .string(candidate.candidate_id),
                "request_id": .string(reqId),
                "current_commit_message": .string(candidate.commit_message),
                "current_plan_version": .int(planVersion)
            ]
        )
    }

    func reconcileV31LunaCommit(candidate: V31CommitCandidateDto) {
        let reqId = lastCommitRequestIds[candidate.candidate_id] ?? ""
        dispatchCommand(
            busyKey: "v31_rec_commit",
            action: "v31_reconcile_commit",
            payload: [
                "candidate_id": .string(candidate.candidate_id),
                "candidate_fingerprint": .string(candidate.candidate_digest),
                "request_id": .string(reqId)
            ]
        )
    }

    /// Authenticated URL for inline image / audio / video preview or file download from `/api/v1/step-file`.
    func stepAttachmentURL(_ att: MobileStepAttachmentDto) -> URL? {
        guard let ep = endpoint, !att.download_url.isEmpty else { return nil }
        let sep = att.download_url.contains("?") ? "&" : "?"
        let encToken = ep.token.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ep.token
        return URL(string: "\(ep.httpBaseURL)\(att.download_url)\(sep)token=\(encToken)")
    }

    /// Loads a step image attachment via authenticated `URLRequest` (`Authorization` + `X-Bridge-Tunnel-Key`) with memory cache.
    func loadAuthenticatedAttachmentImage(_ att: MobileStepAttachmentDto) async -> UIImage? {
        guard let ep = endpoint, !att.download_url.isEmpty else { return nil }
        let cacheKey = "\(ep.httpBaseURL)\(att.download_url)"
        if let cached = attachmentImageCache[cacheKey] {
            return cached
        }
        guard let url = stepAttachmentURL(att) else { return nil }
        var req = URLRequest(url: url)
        applyAuthHeaders(&req, endpoint: ep)
        do {
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let img = UIImage(data: data) else {
                return nil
            }
            if attachmentImageCache.count > 40 {
                attachmentImageCache.removeAll()
            }
            attachmentImageCache[cacheKey] = img
            return img
        } catch {
            return nil
        }
    }

    /// Fetches full untruncated message body + Vietnamese translation on demand from PC.
    func fetchFullMessage(slotId: String, messageUid: String, messageId: UInt64) {
        guard !messageUid.isEmpty, !loadingFullMessageUids.contains(messageUid) else { return }
        loadingFullMessageUids.insert(messageUid)
        dispatchCommand(
            busyKey: "full_msg_\(messageUid)",
            action: "read_full_message",
            payload: [
                "slot_id": .string(slotId),
                "message_uid": .string(messageUid),
                "message_id": .int(Int(messageId))
            ],
            successToast: "",
            onError: { [weak self] _ in
                self?.loadingFullMessageUids.remove(messageUid)
            },
            onResponse: { [weak self] resp in
                guard let self else { return }
                self.loadingFullMessageUids.remove(messageUid)
                guard let obj = resp.data else { return }
                var body = ""
                var tr = ""
                if case .string(let b) = obj["body"] { body = b }
                if case .string(let t) = obj["translated_vi"] { tr = t }
                if !body.isEmpty {
                    self.expandedFullMessages[messageUid] = (body: body, translatedVi: tr)
                }
            }
        )
    }

    /// Fetches full untruncated turn report & prompt on demand from PC.
    func fetchFullTurnReport(taskId: String, turnId: String) {
        guard !turnId.isEmpty, !loadingFullTurnIds.contains(turnId) else { return }
        loadingFullTurnIds.insert(turnId)
        dispatchCommand(
            busyKey: "full_turn_\(turnId)",
            action: "read_full_turn_report",
            payload: [
                "task_id": .string(taskId),
                "turn_id": .string(turnId)
            ],
            successToast: "",
            onError: { [weak self] _ in
                self?.loadingFullTurnIds.remove(turnId)
            },
            onResponse: { [weak self] resp in
                guard let self else { return }
                self.loadingFullTurnIds.remove(turnId)
                guard let obj = resp.data else { return }
                var rep = ""
                var tr = ""
                var pr = ""
                if case .string(let r) = obj["report_text"] { rep = r }
                if case .string(let t) = obj["translated_report_vi"] { tr = t }
                if case .string(let p) = obj["prompt_text"] { pr = p }
                if !rep.isEmpty || !pr.isEmpty {
                    self.expandedFullTurnReports[turnId] = (report: rep, translatedVi: tr, prompt: pr)
                }
            }
        )
    }

    /// Downloads a step attachment generated by Carbon (`npm run dev` output, screenshot, WAV, log, etc.) to a local temp URL for Share/Save.
    func downloadStepAttachmentToTemp(_ att: MobileStepAttachmentDto) async throws -> URL {
        guard let ep = endpoint, let url = stepAttachmentURL(att) else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        applyAuthHeaders(&req, endpoint: ep)
        let (data, resp) = try await urlSession.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let safeName = att.file_name.isEmpty ? "bridge_evidence.bin" : (att.file_name as NSString).lastPathComponent
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
        try? FileManager.default.removeItem(at: dest)
        try data.write(to: dest, options: .atomic)
        return dest
    }

    /// Navigation-only helper to focus and scroll a specific Plan Card (`plan_uid`) into view.
    /// When `awaitSync == true` (e.g. lock-screen `ntfy` deep-link), keeps `pendingFocusPlanUid` intact
    /// until `/api/v1/sync` completes so stale cached Codex messages never trigger a false "not found" toast.
    func navigateToPlanCard(_ planUid: String, awaitSync: Bool = false) {
        let trimmed = planUid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        pendingFocusPlanUid = trimmed
        pendingPlanFocusAwaitingSync = awaitSync
        pendingFocusPlanSeq &+= 1
        selectedTab = 0
        selectedChannel = "codex"
    }

    /// Navigation-only handler when user taps an in-app notification banner (NOTIF-05 / NOTIF-10A).
    func openNotificationBanner(_ banner: NotificationBannerPayload) {
        notificationCenter.dismissActiveBanner()
        if let itemId = banner.notificationItemId {
            notificationCenter.markRead(itemId)
        }
        if banner.variant == .coalescedReconnect || banner.variant == .pcSyncedResolution {
            showNotificationCenterSheet = true
            return
        }
        if !banner.targetPlanUid.isEmpty {
            navigateToPlanCard(banner.targetPlanUid)
        } else if !banner.targetTaskId.isEmpty {
            navigateToWorkflowStep(banner.targetTaskId)
        } else if (0...4).contains(banner.targetPage) {
            selectedTab = banner.targetPage
            if banner.targetPage == 0 {
                let ids = ["codex", "hydrogen", "neon", "carbon", "flexible", "agent6", "neon_orchestrator", "carbon_orchestrator"]
                selectedChannel = (0..<ids.count).contains(banner.targetSlot) ? ids[banner.targetSlot] : "group"
            }
        } else {
            showNotificationCenterSheet = true
        }
    }

    /// Navigation-only handler when the user taps an in-app notification banner (never runs or approves anything).
    func openToastTarget() {
        let page = toastTargetPage
        let slot = toastTargetSlot
        let taskId = toastTargetTaskId
        let planUid = toastTargetPlanUid
        withAnimation(.easeOut(duration: 0.15)) {
            toastMessage = nil
        }
        if !taskId.isEmpty {
            navigateToWorkflowStep(taskId)
        } else if !planUid.isEmpty {
            navigateToPlanCard(planUid)
        } else if (0...4).contains(page) {
            selectedTab = page
            if page == 0 {
                let ids = ["codex", "hydrogen", "neon", "carbon", "flexible", "agent6", "neon_orchestrator", "carbon_orchestrator"]
                if (0..<ids.count).contains(slot) {
                    selectedChannel = ids[slot]
                } else if slot == -1 {
                    selectedChannel = "group"
                }
            }
        }
    }
}
