import CryptoKit
import Foundation

// MARK: - Connection & Pairing Models

struct PairingQRPayload: Equatable, Codable {
    var host: String
    var port: Int
    var nonce: String
    var pin: String
    var pcName: String
    var mode: String = "tailscale"
    var scheme: String = "http"
    var tunnelKey: String = ""

    static func parse(from rawURL: String) -> PairingQRPayload? {
        guard let comps = URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = comps.scheme?.lowercased(),
              scheme == "bridgemobile",
              comps.host?.lowercased() == "pair" else {
            return nil
        }
        let items = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).compactMap { item -> (String, String)? in
            guard let val = item.value else { return nil }
            return (item.name.lowercased(), val)
        })
        guard let host = items["host"], !host.isEmpty else { return nil }
        let modeRaw = (items["m"] ?? items["mode"] ?? "").lowercased()
        let isCf = modeRaw == "cf" || modeRaw == "cloudflare" || host.lowercased().hasSuffix(".trycloudflare.com")
        let mode = isCf ? "cloudflare" : "tailscale"
        let resolvedScheme = (items["scheme"]?.lowercased() == "https" || isCf) ? "https" : "http"
        let defaultPort = isCf ? 443 : 47821
        let port = Int(items["port"] ?? "\(defaultPort)") ?? defaultPort
        let nonce = items["nonce"] ?? ""
        let pin = (items["pin"] ?? "").replacingOccurrences(of: "-", with: "")
        let pc = items["pc"] ?? "Windows PC"
        let tk = (items["tk"] ?? items["tunnel_key"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return PairingQRPayload(
            host: host,
            port: port,
            nonce: nonce,
            pin: pin,
            pcName: pc,
            mode: mode,
            scheme: resolvedScheme,
            tunnelKey: tk
        )
    }
}

struct PairedEndpointConfig: Codable, Equatable {
    var host: String
    var port: Int
    var token: String
    var deviceId: String
    var pcName: String
    var ntfyServer: String
    var ntfyTopic: String
    var serverBootId: String?
    var mode: String
    var scheme: String
    var tunnelKey: String
    var discoveryTopic: String
    var discoveryServer: String

    init(
        host: String,
        port: Int,
        token: String,
        deviceId: String,
        pcName: String,
        ntfyServer: String,
        ntfyTopic: String,
        serverBootId: String? = nil,
        mode: String = "tailscale",
        scheme: String = "http",
        tunnelKey: String = "",
        discoveryTopic: String = "",
        discoveryServer: String = ""
    ) {
        self.host = host
        self.port = port
        self.token = token
        self.deviceId = deviceId
        self.pcName = pcName
        self.ntfyServer = ntfyServer
        self.ntfyTopic = ntfyTopic
        self.serverBootId = serverBootId
        self.mode = mode
        self.scheme = scheme
        self.tunnelKey = tunnelKey
        self.discoveryTopic = discoveryTopic
        self.discoveryServer = discoveryServer
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.host = try c.decode(String.self, forKey: .host)
        self.port = try c.decode(Int.self, forKey: .port)
        self.token = try c.decode(String.self, forKey: .token)
        self.deviceId = try c.decode(String.self, forKey: .deviceId)
        self.pcName = try c.decode(String.self, forKey: .pcName)
        self.ntfyServer = (try? c.decodeIfPresent(String.self, forKey: .ntfyServer)) ?? "https://ntfy.sh"
        self.ntfyTopic = (try? c.decodeIfPresent(String.self, forKey: .ntfyTopic)) ?? ""
        self.serverBootId = try? c.decodeIfPresent(String.self, forKey: .serverBootId)
        self.mode = (try? c.decodeIfPresent(String.self, forKey: .mode)) ?? "tailscale"
        self.scheme = (try? c.decodeIfPresent(String.self, forKey: .scheme)) ?? "http"
        self.tunnelKey = (try? c.decodeIfPresent(String.self, forKey: .tunnelKey)) ?? ""
        self.discoveryTopic = (try? c.decodeIfPresent(String.self, forKey: .discoveryTopic)) ?? ""
        self.discoveryServer = (try? c.decodeIfPresent(String.self, forKey: .discoveryServer)) ?? ""
    }

    var isCloudflare: Bool {
        mode.lowercased() == "cloudflare" || scheme.lowercased() == "https"
    }

    var httpBaseURL: String {
        if scheme.lowercased() == "https" {
            if port == 443 || port <= 0 {
                return "https://\(host)"
            }
            return "https://\(host):\(port)"
        }
        return "http://\(host):\(port)"
    }

    var wsBaseURL: String {
        if scheme.lowercased() == "https" {
            if port == 443 || port <= 0 {
                return "wss://\(host)"
            }
            return "wss://\(host):\(port)"
        }
        return "ws://\(host):\(port)"
    }

    var displayEndpoint: String {
        if scheme.lowercased() == "https" {
            return "https://\(host)"
        }
        return "\(host):\(port)"
    }
}

struct DiscoveredTunnelEndpoint: Codable, Equatable {
    var v: Int
    var host: String
    var scheme: String
    var port: Int
    var ts: Int64
    var boot: String
}

enum TunnelDiscoveryCrypto {
    private static func hexDecode(_ str: String) -> [UInt8]? {
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count % 2 == 0 else { return nil }
        let chars = Array(trimmed.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(chars.count / 2)
        func nibble(_ c: UInt8) -> UInt8? {
            switch c {
            case 48...57: return c - 48
            case 97...102: return c - 87
            case 65...70: return c - 55
            default: return nil
            }
        }
        var i = 0
        while i < chars.count {
            guard let hi = nibble(chars[i]), let lo = nibble(chars[i + 1]) else { return nil }
            out.append((hi << 4) | lo)
            i += 2
        }
        return out
    }

    private static func hexLower(_ bytes: [UInt8]) -> String {
        let digits = Array("0123456789abcdef".utf8)
        var out = Data(capacity: bytes.count * 2)
        for b in bytes {
            out.append(digits[Int(b >> 4)])
            out.append(digits[Int(b & 0x0f)])
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func constantTimeEq(_ a: String, _ b: String) -> Bool {
        let ab = Array(a.utf8)
        let bb = Array(b.utf8)
        guard ab.count == bb.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<ab.count {
            diff |= ab[i] ^ bb[i]
        }
        return diff == 0
    }

    private static func isSafeTunnelHost(_ host: String) -> Bool {
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard h.count >= 8 && h.count <= 120 else { return false }
        if h.contains("..") || h == "api.trycloudflare.com" { return false }
        if h.hasPrefix(".") || h.hasSuffix(".") || h.hasPrefix("-") || h.hasSuffix("-") { return false }
        return h.utf8.allSatisfy { b in
            (b >= 48 && b <= 57) || (b >= 97 && b <= 122) || b == 45 || b == 46
        }
    }

    /// Decrypts and HMAC-SHA256 verifies a `BTUN1.<nonce_hex>.<ct_hex>.<tag_hex>` envelope
    /// bit-for-bit compatible with Rust `src/mobile_sync/tunnel.rs`.
    static func decryptDiscoveryRecord(tunnelKey: String, envelope: String) -> DiscoveredTunnelEndpoint? {
        let cleanKey = tunnelKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanKey.count >= 16 else { return nil }
        let parts = envelope.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".").map(String.init)
        guard parts.count == 4, parts[0] == "BTUN1" else { return nil }
        let nonceHex = parts[1]
        let ctHex = parts[2]
        let tagHex = parts[3].lowercased()
        guard nonceHex.count == 32, tagHex.count == 64 else { return nil }

        let symKey = SymmetricKey(data: Data(cleanKey.utf8))
        let macInput = "BTUN1.\(nonceHex).\(ctHex)"
        let computedMac = HMAC<SHA256>.authenticationCode(for: Data(macInput.utf8), using: symKey)
        let expectedTag = hexLower(Array(computedMac))
        guard constantTimeEq(expectedTag, tagHex) else { return nil }

        guard let ctBytes = hexDecode(ctHex) else { return nil }
        var ptBytes: [UInt8] = []
        ptBytes.reserveCapacity(ctBytes.count)
        let nonceBytes = Array(nonceHex.utf8)
        let prefixBytes = Array("enc|".utf8)
        var offset = 0
        var counter: UInt32 = 0
        while offset < ctBytes.count {
            var msg = Data()
            msg.append(contentsOf: prefixBytes)
            msg.append(contentsOf: nonceBytes)
            msg.append(0x7c) // '|'
            withUnsafeBytes(of: counter.bigEndian) { msg.append(contentsOf: $0) }
            let block = Array(HMAC<SHA256>.authenticationCode(for: msg, using: symKey))
            let take = min(ctBytes.count - offset, 32)
            for i in 0..<take {
                ptBytes.append(ctBytes[offset + i] ^ block[i])
            }
            offset += take
            counter &+= 1
        }
        guard let rec = try? JSONDecoder().decode(DiscoveredTunnelEndpoint.self, from: Data(ptBytes)) else {
            return nil
        }
        guard isSafeTunnelHost(rec.host) else { return nil }
        return rec
    }
}

/// Handshake-only pairing payload decoded independently from initial `state`
/// so a `state` schema mismatch never discards a valid pairing token.
struct PairHandshakeDto: Codable {
    var ok: Bool
    var error: String?
    var message: String?
    var token: String?
    var device_id: String?
    var pc_name: String?
    var server_boot_id: String?
    var tailscale_ip: String?
    var port: Int?
    var sync_mode: String?
    var public_scheme: String?
    var public_host: String?
    var public_port: Int?
    var tunnel_key: String?
    var discovery_topic: String?
    var discovery_server: String?
    var ntfy_server: String?
    var ntfy_topic: String?
    var seq_id: UInt64?
}

/// Optional wrapper used to decode `state` separately after pairing token persistence.
struct PairStateWrapperDto: Codable {
    var state: MobileSyncStateDto?
}

/// Safe diagnostic formatter for `DecodingError` (emits codingPath + key/type only; never logs sensitive values).
func describeDecodingError(_ error: Error) -> String {
    guard let dec = error as? DecodingError else {
        return "Lỗi giải mã dữ liệu (\(type(of: error)))."
    }
    func formatPath(_ path: [CodingKey]) -> String {
        let joined = path.map { key -> String in
            if let idx = key.intValue { return "[\(idx)]" }
            return key.stringValue
        }.joined(separator: ".")
        return joined.isEmpty ? "<root>" : joined
    }
    switch dec {
    case .keyNotFound(let key, let ctx):
        let p = formatPath(ctx.codingPath + [key])
        return "Thiếu khóa JSON '\(p)'."
    case .typeMismatch(let expected, let ctx):
        let p = formatPath(ctx.codingPath)
        return "Sai kiểu dữ liệu tại '\(p)' (cần \(expected))."
    case .valueNotFound(let expected, let ctx):
        let p = formatPath(ctx.codingPath)
        return "Giá trị null không hợp lệ tại '\(p)' (cần \(expected))."
    case .dataCorrupted(let ctx):
        let p = formatPath(ctx.codingPath)
        return "JSON không hợp lệ tại '\(p)'."
    @unknown default:
        return "Lỗi giải mã JSON không xác định."
    }
}

struct PairResponseDto: Codable {
    var ok: Bool
    var error: String?
    var message: String?
    var token: String?
    var device_id: String?
    var pc_name: String?
    var server_boot_id: String?
    var tailscale_ip: String?
    var port: Int?
    var ntfy_server: String?
    var ntfy_topic: String?
    var seq_id: UInt64?
    var state: MobileSyncStateDto?
}

struct SyncEnvelopeDto: Codable {
    var ok: Bool?
    var type: String?
    var server_boot_id: String?
    var up_to_date: Bool?
    var full_resync: Bool?
    var seq_id: UInt64
    var events: [MobileSyncEventDto]?
    var state: MobileSyncStateDto?
}

struct MobileNotificationPayloadDto: Codable, Equatable {
    var tone: String
    var title: String
    var body: String
    var target_page: Int
    var target_slot: Int
    var target_task_id: String?
    var target_turn_id: String?
    var target_plan_uid: String?
    var allow_sound_and_lockscreen: Bool?
}

struct MobileSyncEventDto: Codable, Equatable, Identifiable {
    var seq_id: UInt64
    var timestamp_ms: Int64
    var kind: String
    var summary: String
    var tone: String
    var title: String
    var body: String
    var target_page: Int
    var target_slot: Int
    var target_task_id: String
    var target_plan_uid: String
    var allow_sound_and_lockscreen: Bool
    var notification: MobileNotificationPayloadDto?

    var id: UInt64 { seq_id }

    init(
        seq_id: UInt64,
        timestamp_ms: Int64,
        kind: String,
        summary: String = "",
        tone: String = "blue",
        title: String = "",
        body: String = "",
        target_page: Int = -1,
        target_slot: Int = -1,
        target_task_id: String = "",
        target_plan_uid: String = "",
        allow_sound_and_lockscreen: Bool = true,
        notification: MobileNotificationPayloadDto? = nil
    ) {
        self.seq_id = seq_id
        self.timestamp_ms = timestamp_ms
        self.kind = kind
        self.summary = summary
        self.tone = tone
        self.title = title
        self.body = body
        self.target_page = target_page
        self.target_slot = target_slot
        self.target_task_id = target_task_id
        self.target_plan_uid = target_plan_uid
        self.allow_sound_and_lockscreen = allow_sound_and_lockscreen
        self.notification = notification
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.seq_id = (try? c.decode(UInt64.self, forKey: .seq_id)) ?? 0
        self.timestamp_ms = (try? c.decode(Int64.self, forKey: .timestamp_ms)) ?? 0
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? "snapshot"
        self.summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
        self.notification = try? c.decodeIfPresent(MobileNotificationPayloadDto.self, forKey: .notification)
        self.tone = (try? c.decode(String.self, forKey: .tone)) ?? notification?.tone ?? "blue"
        self.title = (try? c.decode(String.self, forKey: .title)) ?? notification?.title ?? summary
        self.body = (try? c.decode(String.self, forKey: .body)) ?? notification?.body ?? ""
        self.target_page = (try? c.decode(Int.self, forKey: .target_page)) ?? notification?.target_page ?? -1
        self.target_slot = (try? c.decode(Int.self, forKey: .target_slot)) ?? notification?.target_slot ?? -1
        self.target_task_id = (try? c.decodeIfPresent(String.self, forKey: .target_task_id)) ?? notification?.target_task_id ?? ""
        self.target_plan_uid = (try? c.decodeIfPresent(String.self, forKey: .target_plan_uid)) ?? notification?.target_plan_uid ?? ""
        self.allow_sound_and_lockscreen = (try? c.decodeIfPresent(Bool.self, forKey: .allow_sound_and_lockscreen)) ?? notification?.allow_sound_and_lockscreen ?? true
    }
}

struct CommandRequestDto: Codable {
    var client_action_id: String
    var action: String
    var payload: [String: JSONValue]
    var domain: String? = nil
    var expected_revision: UInt64? = nil
}

struct CommandResponseDto: Codable {
    var ok: Bool
    var client_action_id: String?
    var message: String?
    var error: String?
    var server_boot_id: String?
    var seq_id: UInt64?
    var artifact_content_md: String?
    var data: [String: JSONValue]?
    var state: MobileSyncStateDto?

    var resolvedArtifactContentMd: String? {
        if let direct = artifact_content_md, !direct.isEmpty {
            return direct
        }
        if case .string(let s)? = data?["content_md"], !s.isEmpty {
            return s
        }
        return nil
    }
}

enum JSONValue: Codable, Equatable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? c.decode(Int.self) {
            self = .int(i)
        } else if let d = try? c.decode(Double.self) {
            self = .double(d)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let arr = try? c.decode([JSONValue].self) {
            self = .array(arr)
        } else if let obj = try? c.decode([String: JSONValue].self) {
            self = .object(obj)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .int(let i): try c.encode(i)
        case .double(let d): try c.encode(d)
        case .bool(let b): try c.encode(b)
        case .array(let arr): try c.encode(arr)
        case .object(let obj): try c.encode(obj)
        case .null: try c.encodeNil()
        }
    }
}

// MARK: - Complete Authoritative Bridge V2 State Projection (`1:1` with Windows PC)

struct MobileSyncStateDto: Codable, Equatable {
    var server_boot_id: String
    var seq_id: UInt64
    var server_time_ms: Int64
    var pc_name: String
    var language: String
    var active_project_id: String
    var active_project_name: String
    var active_workspace_path: String
    var projects: [MobileProjectDto]
    var quotas: MobileQuotasDto
    var group_messages: [MobileChatMessageDto]
    var slots: [MobileSlotDto]
    var discovered_sessions: MobileDiscoveredSessionsDto
    var workflows: MobileWorkflowsDto
    var governance: MobileGovernanceDto
    var budgets: [MobileBudgetDto]
    var artifacts: [MobileArtifactDto]
    var settings: MobileSettingsDto
    // V3.1 backwards-compatible metadata & revision map
    var default_chat_mode: String
    var max_no_progress_attempts: Int
    var luna_model_id: String
    var luna_effort: String
    var allow_subagent_direct_call: Bool
    var domain_revisions: [String: UInt64]
    var v31_mode_suggestion: String
    var v31_survey_target: String

    init(
        server_boot_id: String = "",
        seq_id: UInt64,
        server_time_ms: Int64,
        pc_name: String,
        language: String,
        active_project_id: String,
        active_project_name: String,
        active_workspace_path: String,
        projects: [MobileProjectDto],
        quotas: MobileQuotasDto,
        group_messages: [MobileChatMessageDto],
        slots: [MobileSlotDto],
        discovered_sessions: MobileDiscoveredSessionsDto,
        workflows: MobileWorkflowsDto,
        governance: MobileGovernanceDto,
        budgets: [MobileBudgetDto],
        artifacts: [MobileArtifactDto],
        settings: MobileSettingsDto,
        default_chat_mode: String = "exchange",
        max_no_progress_attempts: Int = 3,
        luna_model_id: String = "gpt-6-luna",
        luna_effort: String = "low",
        allow_subagent_direct_call: Bool = false,
        domain_revisions: [String: UInt64] = ["workflow": 1, "chat": 1, "grants": 1, "artifacts": 1, "commit": 1, "quality": 1],
        v31_mode_suggestion: String = "",
        v31_survey_target: String = "auto"
    ) {
        self.server_boot_id = server_boot_id
        self.seq_id = seq_id
        self.server_time_ms = server_time_ms
        self.pc_name = pc_name
        self.language = language
        self.active_project_id = active_project_id
        self.active_project_name = active_project_name
        self.active_workspace_path = active_workspace_path
        self.projects = projects
        self.quotas = quotas
        self.group_messages = group_messages
        self.slots = slots
        self.discovered_sessions = discovered_sessions
        self.workflows = workflows
        self.governance = governance
        self.budgets = budgets
        self.artifacts = artifacts
        self.settings = settings
        self.default_chat_mode = default_chat_mode
        self.max_no_progress_attempts = max_no_progress_attempts
        self.luna_model_id = luna_model_id
        self.luna_effort = luna_effort
        self.allow_subagent_direct_call = allow_subagent_direct_call
        self.domain_revisions = domain_revisions
        self.v31_mode_suggestion = v31_mode_suggestion
        self.v31_survey_target = v31_survey_target
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.server_boot_id = (try? c.decode(String.self, forKey: .server_boot_id)) ?? ""
        self.seq_id = (try? c.decode(UInt64.self, forKey: .seq_id)) ?? 0
        self.server_time_ms = (try? c.decode(Int64.self, forKey: .server_time_ms)) ?? 0
        self.pc_name = (try? c.decode(String.self, forKey: .pc_name)) ?? "Windows PC"
        self.language = (try? c.decode(String.self, forKey: .language)) ?? "vi"
        self.active_project_id = (try? c.decode(String.self, forKey: .active_project_id)) ?? ""
        self.active_project_name = (try? c.decode(String.self, forKey: .active_project_name)) ?? ""
        self.active_workspace_path = (try? c.decode(String.self, forKey: .active_workspace_path)) ?? ""
        self.projects = (try? c.decode([MobileProjectDto].self, forKey: .projects)) ?? []
        self.quotas = (try? c.decode(MobileQuotasDto.self, forKey: .quotas)) ?? MobileSyncStateDto.empty.quotas
        self.group_messages = (try? c.decode([MobileChatMessageDto].self, forKey: .group_messages)) ?? []
        self.slots = (try? c.decode([MobileSlotDto].self, forKey: .slots)) ?? []
        self.discovered_sessions = (try? c.decode(MobileDiscoveredSessionsDto.self, forKey: .discovered_sessions))
            ?? MobileDiscoveredSessionsDto(codex_sessions: [], agy_sessions: [], favorites: [])
        self.workflows = (try? c.decode(MobileWorkflowsDto.self, forKey: .workflows)) ?? MobileWorkflowsDto.empty
        self.governance = (try? c.decode(MobileGovernanceDto.self, forKey: .governance))
            ?? MobileGovernanceDto(rules: [], approvals: [], ownerships: [])
        self.budgets = (try? c.decode([MobileBudgetDto].self, forKey: .budgets)) ?? []
        self.artifacts = (try? c.decode([MobileArtifactDto].self, forKey: .artifacts)) ?? []
        self.settings = (try? c.decode(MobileSettingsDto.self, forKey: .settings)) ?? MobileSettingsDto.empty
        self.default_chat_mode = (try? c.decode(String.self, forKey: .default_chat_mode)) ?? "exchange"
        self.max_no_progress_attempts = (try? c.decode(Int.self, forKey: .max_no_progress_attempts)) ?? 3
        self.luna_model_id = (try? c.decode(String.self, forKey: .luna_model_id)) ?? "gpt-6-luna"
        self.luna_effort = (try? c.decode(String.self, forKey: .luna_effort)) ?? "low"
        self.allow_subagent_direct_call = (try? c.decode(Bool.self, forKey: .allow_subagent_direct_call)) ?? false
        self.domain_revisions = (try? c.decode([String: UInt64].self, forKey: .domain_revisions))
            ?? ["workflow": 1, "chat": 1, "grants": 1, "artifacts": 1, "commit": 1, "quality": 1]
        self.v31_mode_suggestion = (try? c.decode(String.self, forKey: .v31_mode_suggestion)) ?? ""
        self.v31_survey_target = (try? c.decodeIfPresent(String.self, forKey: .v31_survey_target)) ?? "auto"
    }

    static let empty = MobileSyncStateDto(
        server_boot_id: "",
        seq_id: 0,
        server_time_ms: 0,
        pc_name: "Chưa kết nối PC",
        language: "vi",
        active_project_id: "",
        active_project_name: "Chưa chọn dự án",
        active_workspace_path: "",
        projects: [],
        quotas: MobileQuotasDto(
            codex_5h_pct: -1,
            codex_wk_pct: -1,
            codex_summary: "Chưa tải hạn mức",
            agy_5h_pct: -1,
            agy_wk_pct: -1,
            agy_summary: "Chưa tải hạn mức",
            refreshing: false
        ),
        group_messages: [],
        slots: [],
        discovered_sessions: MobileDiscoveredSessionsDto(codex_sessions: [], agy_sessions: [], favorites: []),
        workflows: MobileWorkflowsDto.empty,
        governance: MobileGovernanceDto(rules: [], approvals: [], ownerships: []),
        budgets: [],
        artifacts: [],
        settings: MobileSettingsDto.empty
    )
}

struct MobileProjectDto: Codable, Equatable, Identifiable {
    var project_id: String
    var name: String
    var workspace_path: String
    var is_selected: Bool
    var status: String

    var id: String { project_id }
}

struct MobileQuotasDto: Codable, Equatable {
    var codex_5h_pct: Int
    var codex_wk_pct: Int
    var codex_summary: String
    var agy_5h_pct: Int
    var agy_wk_pct: Int
    var agy_summary: String
    var refreshing: Bool
}

struct MobilePlanCardDto: Codable, Equatable {
    var plan_uid: String
    var title: String
    var objective: String
    var target_paths: [String]
    var executor_slot: String
    var verifier_slot: String
    var created_at_label: String
    var created_at_full_label: String
    var display_title: String
    var steps_summary: [String]
    var is_valid: Bool
    var validation_warning: String
    var linked_task_id: String
    var is_approving: Bool
    var raw_plan_markdown: String
    var complexity: String
    var risk_level: String
    var acceptance_mode: String
    var acceptance_scenario_vi: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.plan_uid = (try? c.decode(String.self, forKey: .plan_uid)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.objective = (try? c.decode(String.self, forKey: .objective)) ?? ""
        self.target_paths = (try? c.decode([String].self, forKey: .target_paths)) ?? []
        self.executor_slot = (try? c.decode(String.self, forKey: .executor_slot)) ?? "neon"
        self.verifier_slot = (try? c.decode(String.self, forKey: .verifier_slot)) ?? "carbon"
        self.created_at_label = (try? c.decodeIfPresent(String.self, forKey: .created_at_label)) ?? ""
        self.created_at_full_label = (try? c.decodeIfPresent(String.self, forKey: .created_at_full_label)) ?? ""
        self.display_title = (try? c.decodeIfPresent(String.self, forKey: .display_title)) ?? ""
        self.steps_summary = (try? c.decode([String].self, forKey: .steps_summary)) ?? []
        self.is_valid = (try? c.decode(Bool.self, forKey: .is_valid)) ?? true
        self.validation_warning = (try? c.decode(String.self, forKey: .validation_warning)) ?? ""
        self.linked_task_id = (try? c.decode(String.self, forKey: .linked_task_id)) ?? ""
        self.is_approving = (try? c.decode(Bool.self, forKey: .is_approving)) ?? false
        self.raw_plan_markdown = (try? c.decode(String.self, forKey: .raw_plan_markdown)) ?? ""
        self.complexity = (try? c.decode(String.self, forKey: .complexity)) ?? ""
        self.risk_level = (try? c.decode(String.self, forKey: .risk_level)) ?? ""
        self.acceptance_mode = (try? c.decodeIfPresent(String.self, forKey: .acceptance_mode)) ?? ""
        self.acceptance_scenario_vi = (try? c.decodeIfPresent(String.self, forKey: .acceptance_scenario_vi)) ?? ""
    }
}

struct MobileChatMessageDto: Codable, Equatable, Identifiable {
    var id: UInt64
    var message_uid: String
    var translation_key: String
    var slot_id: String
    var sender_kind: String      // "you" | "agent" | "bridge" | "error"
    var author: String
    var model_badge: String
    var meta: String
    var body: String
    var translated_vi: String
    var is_translating: Bool
    var translation_error: String
    var status: String
    var status_text: String
    var streaming: Bool
    var created_at_ms: Int64
    var plan_card: MobilePlanCardDto?
    // Item 2B: Real send timestamp, exact Flowcard turn link, and human-readable long report summary
    var sent_time_label: String
    var flowcard_code: String
    var flowcard_step_title: String
    var flowcard_turn_label: String
    var flowcard_executed_at: String
    var flowcard_result_at: String
    var flowcard_task_id: String
    var flowcard_turn_id: String
    var flowcard_status_label: String
    var flowcard_status_tone: String
    var flowcard_missing_note: String
    var is_long_report: Bool
    var report_summary_headline: String
    var report_summary_impact: String
    var report_summary_action: String
    var report_verdict_label: String
    var report_verdict_tone: String
    var body_truncated: Bool
    var full_body_bytes: Int

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedId = (try? c.decode(UInt64.self, forKey: .id)) ?? 0
        self.id = decodedId
        let rawUid = (try? c.decode(String.self, forKey: .message_uid)) ?? ""
        let uid = rawUid.isEmpty ? "\(decodedId)" : rawUid
        let sid = (try? c.decode(String.self, forKey: .slot_id)) ?? "codex"
        self.message_uid = uid
        self.slot_id = sid
        self.translation_key = (try? c.decode(String.self, forKey: .translation_key)) ?? "msg:\(sid):\(uid)"
        self.sender_kind = (try? c.decode(String.self, forKey: .sender_kind)) ?? "agent"
        self.author = (try? c.decode(String.self, forKey: .author)) ?? sid.capitalized
        self.model_badge = (try? c.decode(String.self, forKey: .model_badge)) ?? ""
        self.meta = (try? c.decode(String.self, forKey: .meta)) ?? ""
        self.body = (try? c.decode(String.self, forKey: .body)) ?? ""
        self.translated_vi = (try? c.decode(String.self, forKey: .translated_vi)) ?? ""
        self.is_translating = (try? c.decode(Bool.self, forKey: .is_translating)) ?? false
        self.translation_error = (try? c.decode(String.self, forKey: .translation_error)) ?? ""
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "completed"
        self.status_text = (try? c.decode(String.self, forKey: .status_text)) ?? ""
        self.streaming = (try? c.decode(Bool.self, forKey: .streaming)) ?? false
        self.created_at_ms = (try? c.decode(Int64.self, forKey: .created_at_ms)) ?? 0
        self.plan_card = try? c.decodeIfPresent(MobilePlanCardDto.self, forKey: .plan_card)
        self.sent_time_label = (try? c.decodeIfPresent(String.self, forKey: .sent_time_label)) ?? ""
        self.flowcard_code = (try? c.decodeIfPresent(String.self, forKey: .flowcard_code)) ?? ""
        self.flowcard_step_title = (try? c.decodeIfPresent(String.self, forKey: .flowcard_step_title)) ?? ""
        self.flowcard_turn_label = (try? c.decodeIfPresent(String.self, forKey: .flowcard_turn_label)) ?? ""
        self.flowcard_executed_at = (try? c.decodeIfPresent(String.self, forKey: .flowcard_executed_at)) ?? ""
        self.flowcard_result_at = (try? c.decodeIfPresent(String.self, forKey: .flowcard_result_at)) ?? ""
        self.flowcard_task_id = (try? c.decodeIfPresent(String.self, forKey: .flowcard_task_id)) ?? ""
        self.flowcard_turn_id = (try? c.decodeIfPresent(String.self, forKey: .flowcard_turn_id)) ?? ""
        self.flowcard_status_label = (try? c.decodeIfPresent(String.self, forKey: .flowcard_status_label)) ?? ""
        self.flowcard_status_tone = (try? c.decodeIfPresent(String.self, forKey: .flowcard_status_tone)) ?? ""
        self.flowcard_missing_note = (try? c.decodeIfPresent(String.self, forKey: .flowcard_missing_note)) ?? ""
        self.is_long_report = (try? c.decodeIfPresent(Bool.self, forKey: .is_long_report)) ?? false
        self.report_summary_headline = (try? c.decodeIfPresent(String.self, forKey: .report_summary_headline)) ?? ""
        self.report_summary_impact = (try? c.decodeIfPresent(String.self, forKey: .report_summary_impact)) ?? ""
        self.report_summary_action = (try? c.decodeIfPresent(String.self, forKey: .report_summary_action)) ?? ""
        self.report_verdict_label = (try? c.decodeIfPresent(String.self, forKey: .report_verdict_label)) ?? ""
        self.report_verdict_tone = (try? c.decodeIfPresent(String.self, forKey: .report_verdict_tone)) ?? ""
        self.body_truncated = (try? c.decodeIfPresent(Bool.self, forKey: .body_truncated)) ?? false
        self.full_body_bytes = (try? c.decodeIfPresent(Int.self, forKey: .full_body_bytes)) ?? 0
    }
}

struct MobileSlotDto: Codable, Equatable, Identifiable {
    var slot_id: String          // "codex" | "hydrogen" | "neon" | "carbon" | "flexible" | "agent6"
    var slot_number: String      // "01" .. "06"
    var display_name: String
    var provider: String
    var connection_state: String
    var is_connected: Bool
    var is_connecting: Bool
    var is_busy: Bool
    var is_cancelling: Bool
    var operation_state: String
    var selected_session_id: String
    var selected_session_title: String
    var model_label: String
    var effort_label: String
    var role_label: String
    var current_assignment: String
    var error: String
    var pending_approval_count: Int
    var needs_unknown_ack: Bool
    var needs_ownership_reconcile: Bool
    var messages: [MobileChatMessageDto]
    var history_has_more: Bool
    var history_loading: Bool
    var is_orchestrator: Bool
    var is_read_only: Bool
    var supports_session_recovery: Bool
    var runtime_capabilities_label: String
    var active_recovery_session_id: String
    var active_recovery_workflow_id: String
    var active_recovery_step_id: String

    var id: String { slot_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.slot_id = (try? c.decode(String.self, forKey: .slot_id)) ?? ""
        self.slot_number = (try? c.decode(String.self, forKey: .slot_number)) ?? ""
        self.display_name = (try? c.decode(String.self, forKey: .display_name)) ?? ""
        self.provider = (try? c.decode(String.self, forKey: .provider)) ?? ""
        self.connection_state = (try? c.decode(String.self, forKey: .connection_state)) ?? ""
        self.is_connected = (try? c.decode(Bool.self, forKey: .is_connected)) ?? false
        self.is_connecting = (try? c.decode(Bool.self, forKey: .is_connecting)) ?? false
        self.is_busy = (try? c.decode(Bool.self, forKey: .is_busy)) ?? false
        self.is_cancelling = (try? c.decode(Bool.self, forKey: .is_cancelling)) ?? false
        self.operation_state = (try? c.decode(String.self, forKey: .operation_state)) ?? ""
        self.selected_session_id = (try? c.decode(String.self, forKey: .selected_session_id)) ?? ""
        self.selected_session_title = (try? c.decode(String.self, forKey: .selected_session_title)) ?? ""
        self.model_label = (try? c.decode(String.self, forKey: .model_label)) ?? ""
        self.effort_label = (try? c.decode(String.self, forKey: .effort_label)) ?? ""
        self.role_label = (try? c.decode(String.self, forKey: .role_label)) ?? ""
        self.current_assignment = (try? c.decode(String.self, forKey: .current_assignment)) ?? ""
        self.error = (try? c.decode(String.self, forKey: .error)) ?? ""
        self.pending_approval_count = (try? c.decode(Int.self, forKey: .pending_approval_count)) ?? 0
        self.needs_unknown_ack = (try? c.decode(Bool.self, forKey: .needs_unknown_ack)) ?? false
        self.needs_ownership_reconcile = (try? c.decode(Bool.self, forKey: .needs_ownership_reconcile)) ?? false
        self.messages = (try? c.decode([MobileChatMessageDto].self, forKey: .messages)) ?? []
        self.history_has_more = (try? c.decode(Bool.self, forKey: .history_has_more)) ?? false
        self.history_loading = (try? c.decode(Bool.self, forKey: .history_loading)) ?? false
        self.is_orchestrator = (try? c.decode(Bool.self, forKey: .is_orchestrator)) ?? false
        self.is_read_only = (try? c.decode(Bool.self, forKey: .is_read_only)) ?? true
        self.supports_session_recovery = (try? c.decode(Bool.self, forKey: .supports_session_recovery)) ?? false
        self.runtime_capabilities_label = (try? c.decode(String.self, forKey: .runtime_capabilities_label)) ?? ""
        self.active_recovery_session_id = (try? c.decode(String.self, forKey: .active_recovery_session_id)) ?? ""
        self.active_recovery_workflow_id = (try? c.decode(String.self, forKey: .active_recovery_workflow_id)) ?? ""
        self.active_recovery_step_id = (try? c.decode(String.self, forKey: .active_recovery_step_id)) ?? ""
    }
}

struct MobileSessionItemDto: Codable, Equatable, Identifiable {
    var provider: String
    var session_id: String
    var title: String
    var cwd: String
    var updated_at: String
    var is_favorite: Bool
    var assigned_slot: String
    var is_available: Bool

    var id: String { "\(provider):\(session_id)" }

    enum ExtraKeys: String, CodingKey {
        case bound_slot_id
        case last_updated_at
        case status
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let extra = try decoder.container(keyedBy: ExtraKeys.self)
        self.provider = (try? c.decode(String.self, forKey: .provider)) ?? "agy"
        self.session_id = (try? c.decode(String.self, forKey: .session_id)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.cwd = (try? c.decode(String.self, forKey: .cwd)) ?? ""
        self.updated_at = (try? c.decode(String.self, forKey: .updated_at))
            ?? (try? extra.decode(String.self, forKey: .last_updated_at))
            ?? ""
        self.is_favorite = (try? c.decode(Bool.self, forKey: .is_favorite)) ?? true
        let assigned = (try? c.decode(String.self, forKey: .assigned_slot))
            ?? (try? extra.decode(String.self, forKey: .bound_slot_id))
            ?? ""
        self.assigned_slot = assigned
        if let avail = try? c.decode(Bool.self, forKey: .is_available) {
            self.is_available = avail
        } else {
            let st = (try? extra.decode(String.self, forKey: .status)) ?? "available"
            self.is_available = assigned.isEmpty && st.lowercased() != "unavailable"
        }
    }
}

struct MobileDiscoveredSessionsDto: Codable, Equatable {
    var codex_sessions: [MobileSessionItemDto]
    var agy_sessions: [MobileSessionItemDto]
    var favorites: [MobileSessionItemDto]
}

struct MobileBannerActionDto: Codable, Equatable, Identifiable {
    var id: String
    var label: String
    var busy_label: String
    var style: String
    var command: String
    var payload: [String: JSONValue]
    var confirm_prompt: String?
    var navigate_tab: Int?
    var enabled: Bool

    init(
        id: String,
        label: String,
        busy_label: String = "Đang xử lý...",
        style: String = "primary",
        command: String,
        payload: [String: JSONValue] = [:],
        confirm_prompt: String? = nil,
        navigate_tab: Int? = nil,
        enabled: Bool = true
    ) {
        self.id = id
        self.label = label
        self.busy_label = busy_label
        self.style = style
        self.command = command
        self.payload = payload
        self.confirm_prompt = confirm_prompt
        self.navigate_tab = navigate_tab
        self.enabled = enabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        self.label = (try? c.decode(String.self, forKey: .label)) ?? ""
        self.busy_label = (try? c.decode(String.self, forKey: .busy_label)) ?? "Đang xử lý..."
        self.style = (try? c.decode(String.self, forKey: .style)) ?? "primary"
        self.command = (try? c.decode(String.self, forKey: .command)) ?? ""
        self.payload = (try? c.decode([String: JSONValue].self, forKey: .payload)) ?? [:]
        self.confirm_prompt = try? c.decodeIfPresent(String.self, forKey: .confirm_prompt)
        self.navigate_tab = try? c.decodeIfPresent(Int.self, forKey: .navigate_tab)
        self.enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
    }
}

struct MobileBannerDto: Codable, Equatable {
    var kind: String
    var tone: String
    var icon: String
    var title: String
    var body: String
    var actions: [MobileBannerActionDto]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? "info"
        self.tone = (try? c.decode(String.self, forKey: .tone)) ?? "blue"
        self.icon = (try? c.decode(String.self, forKey: .icon)) ?? "info.circle.fill"
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.body = (try? c.decode(String.self, forKey: .body)) ?? ""
        self.actions = (try? c.decode([MobileBannerActionDto].self, forKey: .actions)) ?? []
    }
}

struct MobileWorkflowTurnDto: Codable, Equatable, Identifiable {
    var turn_id: String
    var attempt_id: String
    var operation_id: String
    var task_id: String
    var attempt_index: Int
    var sequence_order: Int
    var kind: String
    var action_label: String
    var slot_id: String
    var slot_name: String
    var time_label: String
    var started_time_label: String
    var ended_time_label: String
    var outcome_kind: String
    var outcome_label: String
    var outcome_tone: String
    var headline: String
    var summary_line: String
    var has_report: Bool
    var missing_report_note: String
    var report_text: String
    var evidence_key: String
    var translated_report_vi: String
    var is_translating: Bool
    var translation_error: String
    var prompt_text: String
    var prompt_truncated: Bool
    var assembly_mode: String
    var is_blind_review: Bool
    var routing_badge: String
    var routing_rationale: String
    var can_retry: Bool
    var report_truncated: Bool
    var turn_analysis: MobileLightAnalysisDto?

    var id: String { turn_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let tid = (try? c.decode(String.self, forKey: .turn_id)) ?? ""
        let opId = (try? c.decode(String.self, forKey: .operation_id)) ?? ""
        self.turn_id = tid.isEmpty ? "op:\(opId)" : tid
        self.attempt_id = (try? c.decode(String.self, forKey: .attempt_id)) ?? ""
        self.operation_id = opId
        self.task_id = (try? c.decode(String.self, forKey: .task_id)) ?? ""
        self.attempt_index = (try? c.decode(Int.self, forKey: .attempt_index)) ?? 1
        self.sequence_order = (try? c.decode(Int.self, forKey: .sequence_order)) ?? 1
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? ""
        self.action_label = (try? c.decode(String.self, forKey: .action_label)) ?? ""
        self.slot_id = (try? c.decode(String.self, forKey: .slot_id)) ?? ""
        self.slot_name = (try? c.decode(String.self, forKey: .slot_name)) ?? ""
        self.time_label = (try? c.decode(String.self, forKey: .time_label)) ?? "Không rõ giờ"
        self.started_time_label = (try? c.decode(String.self, forKey: .started_time_label)) ?? ""
        self.ended_time_label = (try? c.decode(String.self, forKey: .ended_time_label)) ?? ""
        self.outcome_kind = (try? c.decode(String.self, forKey: .outcome_kind)) ?? "pending"
        self.outcome_label = (try? c.decode(String.self, forKey: .outcome_label)) ?? ""
        self.outcome_tone = (try? c.decode(String.self, forKey: .outcome_tone)) ?? "gray"
        self.headline = (try? c.decode(String.self, forKey: .headline)) ?? ""
        self.summary_line = (try? c.decode(String.self, forKey: .summary_line)) ?? ""
        self.has_report = (try? c.decode(Bool.self, forKey: .has_report)) ?? false
        self.missing_report_note = (try? c.decode(String.self, forKey: .missing_report_note)) ?? ""
        self.report_text = (try? c.decode(String.self, forKey: .report_text)) ?? ""
        self.evidence_key = (try? c.decode(String.self, forKey: .evidence_key)) ?? ""
        self.translated_report_vi = (try? c.decode(String.self, forKey: .translated_report_vi)) ?? ""
        self.is_translating = (try? c.decode(Bool.self, forKey: .is_translating)) ?? false
        self.translation_error = (try? c.decode(String.self, forKey: .translation_error)) ?? ""
        self.prompt_text = (try? c.decode(String.self, forKey: .prompt_text)) ?? ""
        self.prompt_truncated = (try? c.decode(Bool.self, forKey: .prompt_truncated)) ?? false
        self.assembly_mode = (try? c.decode(String.self, forKey: .assembly_mode)) ?? ""
        self.is_blind_review = (try? c.decode(Bool.self, forKey: .is_blind_review)) ?? false
        self.routing_badge = (try? c.decode(String.self, forKey: .routing_badge)) ?? ""
        self.routing_rationale = (try? c.decode(String.self, forKey: .routing_rationale)) ?? ""
        self.can_retry = (try? c.decode(Bool.self, forKey: .can_retry)) ?? false
        self.report_truncated = (try? c.decodeIfPresent(Bool.self, forKey: .report_truncated)) ?? false
        self.turn_analysis = try? c.decodeIfPresent(MobileLightAnalysisDto.self, forKey: .turn_analysis)
    }
}

struct MobileScopeEvidenceRefDto: Codable, Equatable, Identifiable {
    var path: String
    var line: Int?
    var display_label: String

    var id: String { "\(path):\(line ?? 0)" }

    init(path: String = "", line: Int? = nil, display_label: String = "") {
        self.path = path
        self.line = line
        self.display_label = display_label
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.path = (try? c.decode(String.self, forKey: .path)) ?? ""
        self.line = try? c.decodeIfPresent(Int.self, forKey: .line)
        let lbl = (try? c.decode(String.self, forKey: .display_label)) ?? ""
        if !lbl.isEmpty {
            self.display_label = lbl
        } else if let l = self.line, l > 0 {
            self.display_label = "\(self.path) · dòng \(l)"
        } else {
            self.display_label = self.path
        }
    }
}

struct MobileScopeExpansionDto: Codable, Equatable, Identifiable {
    var approval_id: String
    var status: String
    var status_label: String
    var status_tone: String
    var source: String
    var source_label: String
    var proposer_label: String
    var detected_step_label: String
    var source_op_id: String
    var score_badge: String
    var summary: String
    var passed_summary: String
    var failure_reason: String
    var reason: String
    var evidence_excerpt: String
    var evidence_refs: [MobileScopeEvidenceRefDto]
    var candidate_paths: [String]
    var selection_mode: String
    var next_step_note: String
    var current_paths: [String]
    var proposed_add_paths: [String]
    var after_paths: [String]
    var saved_paths: [String]
    var can_approve_da3: Bool
    var can_run_repair_step: Bool
    var repair_dispatched_op_id: String
    var updated_at_label: String
    var decision_note: String

    var id: String { approval_id.isEmpty ? "suggested-\(source_op_id)-\(proposed_add_paths.joined(separator: ","))" : approval_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.approval_id = (try? c.decode(String.self, forKey: .approval_id)) ?? ""
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "pending"
        self.status_label = (try? c.decode(String.self, forKey: .status_label)) ?? "Chờ duyệt thêm tệp"
        self.status_tone = (try? c.decode(String.self, forKey: .status_tone)) ?? "amber"
        self.source = (try? c.decode(String.self, forKey: .source)) ?? "structured_block"
        self.source_label = (try? c.decodeIfPresent(String.self, forKey: .source_label)) ?? ""
        self.proposer_label = (try? c.decode(String.self, forKey: .proposer_label)) ?? ""
        self.detected_step_label = (try? c.decode(String.self, forKey: .detected_step_label)) ?? ""
        self.source_op_id = (try? c.decode(String.self, forKey: .source_op_id)) ?? ""
        self.score_badge = (try? c.decode(String.self, forKey: .score_badge)) ?? ""
        self.summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
        self.passed_summary = (try? c.decodeIfPresent(String.self, forKey: .passed_summary)) ?? ""
        self.failure_reason = (try? c.decodeIfPresent(String.self, forKey: .failure_reason)) ?? ""
        self.reason = (try? c.decode(String.self, forKey: .reason)) ?? ""
        self.evidence_excerpt = (try? c.decode(String.self, forKey: .evidence_excerpt)) ?? ""
        self.evidence_refs = (try? c.decodeIfPresent([MobileScopeEvidenceRefDto].self, forKey: .evidence_refs)) ?? []
        self.candidate_paths = (try? c.decodeIfPresent([String].self, forKey: .candidate_paths)) ?? []
        self.selection_mode = (try? c.decodeIfPresent(String.self, forKey: .selection_mode)) ?? "prefilled"
        self.next_step_note = (try? c.decode(String.self, forKey: .next_step_note)) ?? ""
        self.current_paths = (try? c.decode([String].self, forKey: .current_paths)) ?? []
        self.proposed_add_paths = (try? c.decode([String].self, forKey: .proposed_add_paths)) ?? []
        self.after_paths = (try? c.decode([String].self, forKey: .after_paths)) ?? []
        self.saved_paths = (try? c.decode([String].self, forKey: .saved_paths)) ?? []
        self.can_approve_da3 = (try? c.decode(Bool.self, forKey: .can_approve_da3)) ?? false
        self.can_run_repair_step = (try? c.decode(Bool.self, forKey: .can_run_repair_step)) ?? false
        self.repair_dispatched_op_id = (try? c.decode(String.self, forKey: .repair_dispatched_op_id)) ?? ""
        self.updated_at_label = (try? c.decode(String.self, forKey: .updated_at_label)) ?? ""
        self.decision_note = (try? c.decode(String.self, forKey: .decision_note)) ?? ""
    }
}

struct MobileStepAttachmentDto: Codable, Equatable, Identifiable {
    var attachment_id: String
    var task_id: String
    var file_name: String
    var media_kind: String       // "image" | "audio" | "video" | "file"
    var mime_type: String
    var size_bytes: UInt64
    var size_label: String
    var local_path: String
    var download_url: String

    var id: String { attachment_id.isEmpty ? "\(task_id)::\(file_name)" : attachment_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.attachment_id = (try? c.decodeIfPresent(String.self, forKey: .attachment_id)) ?? ""
        self.task_id = (try? c.decodeIfPresent(String.self, forKey: .task_id)) ?? ""
        self.file_name = (try? c.decodeIfPresent(String.self, forKey: .file_name)) ?? "file"
        self.media_kind = (try? c.decodeIfPresent(String.self, forKey: .media_kind)) ?? "file"
        self.mime_type = (try? c.decodeIfPresent(String.self, forKey: .mime_type)) ?? "application/octet-stream"
        self.size_bytes = (try? c.decodeIfPresent(UInt64.self, forKey: .size_bytes)) ?? 0
        self.size_label = (try? c.decodeIfPresent(String.self, forKey: .size_label)) ?? ""
        self.local_path = (try? c.decodeIfPresent(String.self, forKey: .local_path)) ?? ""
        self.download_url = (try? c.decodeIfPresent(String.self, forKey: .download_url)) ?? ""
    }
}

struct MobileProposedTailStepDto: Codable, Equatable, Identifiable {
    var step_number: Int
    var title: String
    var objective: String
    var target_paths: [String]

    var id: String { "\(step_number)::\(title)" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.step_number = (try? c.decodeIfPresent(Int.self, forKey: .step_number)) ?? 1
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.objective = (try? c.decodeIfPresent(String.self, forKey: .objective)) ?? ""
        self.target_paths = (try? c.decodeIfPresent([String].self, forKey: .target_paths)) ?? []
    }
}

struct MobileForwardReplanDto: Codable, Equatable {
    var anchor_task_id: String
    var from_step_number: Int
    var old_total_steps: Int
    var new_total_steps: Int
    var locked_completed_steps: [String]
    var reason_vi: String
    var proposed_tail_steps: [MobileProposedTailStepDto]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.anchor_task_id = (try? c.decodeIfPresent(String.self, forKey: .anchor_task_id)) ?? ""
        self.from_step_number = (try? c.decodeIfPresent(Int.self, forKey: .from_step_number)) ?? 1
        self.old_total_steps = (try? c.decodeIfPresent(Int.self, forKey: .old_total_steps)) ?? 1
        self.new_total_steps = (try? c.decodeIfPresent(Int.self, forKey: .new_total_steps)) ?? 1
        self.locked_completed_steps = (try? c.decodeIfPresent([String].self, forKey: .locked_completed_steps)) ?? []
        self.reason_vi = (try? c.decodeIfPresent(String.self, forKey: .reason_vi)) ?? ""
        self.proposed_tail_steps = (try? c.decodeIfPresent([MobileProposedTailStepDto].self, forKey: .proposed_tail_steps)) ?? []
    }
}

struct MobileCommitSuggestionDto: Codable, Equatable {
    var task_id: String
    var scope_label: String
    var commit_message: String
    var designated_files: [String]
    var already_staged_files: [String]
    var deleted_files: [String]
    var luna_available: Bool
    var committed_hash: String
    var commit_error: String
    var excluded_junk_count: Int
    var suggested_ignore_rules: [String]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.task_id = (try? c.decodeIfPresent(String.self, forKey: .task_id)) ?? ""
        self.scope_label = (try? c.decodeIfPresent(String.self, forKey: .scope_label)) ?? ""
        self.commit_message = (try? c.decodeIfPresent(String.self, forKey: .commit_message)) ?? ""
        self.designated_files = (try? c.decodeIfPresent([String].self, forKey: .designated_files)) ?? []
        self.already_staged_files = (try? c.decodeIfPresent([String].self, forKey: .already_staged_files)) ?? []
        self.deleted_files = (try? c.decodeIfPresent([String].self, forKey: .deleted_files)) ?? []
        self.luna_available = (try? c.decodeIfPresent(Bool.self, forKey: .luna_available)) ?? true
        self.committed_hash = (try? c.decodeIfPresent(String.self, forKey: .committed_hash)) ?? ""
        self.commit_error = (try? c.decodeIfPresent(String.self, forKey: .commit_error)) ?? ""
        self.excluded_junk_count = (try? c.decodeIfPresent(Int.self, forKey: .excluded_junk_count)) ?? 0
        self.suggested_ignore_rules = (try? c.decodeIfPresent([String].self, forKey: .suggested_ignore_rules)) ?? []
    }
}

struct MobilePermissionItemDto: Codable, Equatable, Identifiable {
    var item_id: String
    var kind: String
    var title: String
    var actor_label: String
    var reason_vi: String
    var selected_by_default: Bool

    var id: String { item_id }
}

struct MobileLightAnalysisDto: Codable, Equatable {
    var key: String
    var target_kind: String
    var agent_label: String
    var status: String
    var analysis_vi: String
    var updated_at_label: String
}

struct MobileOriginalStepDto: Codable, Equatable, Identifiable {
    var step_number: Int
    var task_id: String
    var title: String
    var full_title: String
    var objective: String
    var status_kind: String
    var status_label: String
    var status_tone: String
    var counts_as_passed: Bool
    var needs_attention: Bool
    var needs_reverify: Bool
    var needs_reassessment: Bool
    var reassessment_budget_label: String
    var prior_acceptance_note: String
    var issue_headline: String
    var issue_detail: String
    var impact_summary: String
    var action_needed: String
    var latest_actor: String
    var latest_time_label: String
    var latest_turn_id: String
    var has_fix_proposal: Bool
    var fix_proposal_turn_id: String
    var fix_proposal_text: String
    var target_paths: [String]
    var activity_count: Int
    var turns: [MobileWorkflowTurnDto]
    var scope_expansion: MobileScopeExpansionDto?
    var blocker_case: String
    var codex_explanation_vi: String
    var attachments: [MobileStepAttachmentDto]
    var forward_replan: MobileForwardReplanDto?
    var commit_suggestion: MobileCommitSuggestionDto?
    var can_start_step: Bool
    var pending_permission_items: [MobilePermissionItemDto]
    var rejected_permission_summary: String
    var step_analysis: MobileLightAnalysisDto?
    var plan_adjustment_status: String

    var id: String { task_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.step_number = (try? c.decode(Int.self, forKey: .step_number)) ?? 1
        self.task_id = (try? c.decode(String.self, forKey: .task_id)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.full_title = (try? c.decode(String.self, forKey: .full_title)) ?? ""
        self.objective = (try? c.decode(String.self, forKey: .objective)) ?? ""
        self.status_kind = (try? c.decode(String.self, forKey: .status_kind)) ?? "pending"
        self.status_label = (try? c.decode(String.self, forKey: .status_label)) ?? "Đang chờ"
        self.status_tone = (try? c.decode(String.self, forKey: .status_tone)) ?? "gray"
        self.counts_as_passed = (try? c.decode(Bool.self, forKey: .counts_as_passed)) ?? false
        self.needs_attention = (try? c.decode(Bool.self, forKey: .needs_attention)) ?? false
        self.needs_reverify = (try? c.decode(Bool.self, forKey: .needs_reverify)) ?? false
        self.needs_reassessment = (try? c.decodeIfPresent(Bool.self, forKey: .needs_reassessment)) ?? false
        self.reassessment_budget_label = (try? c.decodeIfPresent(String.self, forKey: .reassessment_budget_label)) ?? "0/2"
        self.prior_acceptance_note = (try? c.decode(String.self, forKey: .prior_acceptance_note)) ?? ""
        self.issue_headline = (try? c.decode(String.self, forKey: .issue_headline)) ?? ""
        self.issue_detail = (try? c.decode(String.self, forKey: .issue_detail)) ?? ""
        self.impact_summary = (try? c.decode(String.self, forKey: .impact_summary)) ?? ""
        self.action_needed = (try? c.decode(String.self, forKey: .action_needed)) ?? ""
        self.latest_actor = (try? c.decode(String.self, forKey: .latest_actor)) ?? ""
        self.latest_time_label = (try? c.decode(String.self, forKey: .latest_time_label)) ?? ""
        self.latest_turn_id = (try? c.decode(String.self, forKey: .latest_turn_id)) ?? ""
        self.has_fix_proposal = (try? c.decode(Bool.self, forKey: .has_fix_proposal)) ?? false
        self.fix_proposal_turn_id = (try? c.decode(String.self, forKey: .fix_proposal_turn_id)) ?? ""
        self.fix_proposal_text = (try? c.decode(String.self, forKey: .fix_proposal_text)) ?? ""
        self.target_paths = (try? c.decode([String].self, forKey: .target_paths)) ?? []
        let decodedTurns = (try? c.decode([MobileWorkflowTurnDto].self, forKey: .turns)) ?? []
        self.turns = decodedTurns
        self.activity_count = (try? c.decode(Int.self, forKey: .activity_count)) ?? decodedTurns.count
        self.scope_expansion = try? c.decodeIfPresent(MobileScopeExpansionDto.self, forKey: .scope_expansion)
        self.blocker_case = (try? c.decodeIfPresent(String.self, forKey: .blocker_case)) ?? ""
        self.codex_explanation_vi = (try? c.decodeIfPresent(String.self, forKey: .codex_explanation_vi)) ?? ""
        self.attachments = (try? c.decodeIfPresent([MobileStepAttachmentDto].self, forKey: .attachments)) ?? []
        self.forward_replan = try? c.decodeIfPresent(MobileForwardReplanDto.self, forKey: .forward_replan)
        self.commit_suggestion = try? c.decodeIfPresent(MobileCommitSuggestionDto.self, forKey: .commit_suggestion)
        self.can_start_step = (try? c.decodeIfPresent(Bool.self, forKey: .can_start_step)) ?? false
        self.pending_permission_items = (try? c.decodeIfPresent([MobilePermissionItemDto].self, forKey: .pending_permission_items)) ?? []
        self.rejected_permission_summary = (try? c.decodeIfPresent(String.self, forKey: .rejected_permission_summary)) ?? ""
        self.step_analysis = try? c.decodeIfPresent(MobileLightAnalysisDto.self, forKey: .step_analysis)
        self.plan_adjustment_status = (try? c.decodeIfPresent(String.self, forKey: .plan_adjustment_status)) ?? ""
    }
}

struct V31PermissionRequestDto: Codable, Equatable, Identifiable {
    var request_id: String
    var workflow_id: String
    var stage_id: String
    var step_id: String
    var orchestrator_slot_id: String
    var orchestrator_agent: String
    var required_op: String
    var file_scope: [String]
    var command_spec: String
    var gui_required: Bool
    var ttl_minutes: Int
    var reason: String
    var status: String
    var grant_id: String
    var created_at_ms: Int64
    var decided_at_ms: Int64?
    var work_description: String
    var machine_name: String
    var workspace_root: String
    var file_reasons: [String: String]
    var approved_files: [String]
    var scope_limits: String
    var impact_if_denied: String
    var more_info_note: String
    var id: String { request_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.request_id = (try? c.decode(String.self, forKey: .request_id)) ?? ""
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.stage_id = (try? c.decode(String.self, forKey: .stage_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.orchestrator_slot_id = (try? c.decode(String.self, forKey: .orchestrator_slot_id)) ?? "carbon_orchestrator"
        self.orchestrator_agent = (try? c.decode(String.self, forKey: .orchestrator_agent)) ?? ""
        self.required_op = (try? c.decode(String.self, forKey: .required_op)) ?? "gui_control"
        self.file_scope = (try? c.decode([String].self, forKey: .file_scope)) ?? []
        self.command_spec = (try? c.decode(String.self, forKey: .command_spec)) ?? ""
        self.gui_required = (try? c.decode(Bool.self, forKey: .gui_required)) ?? false
        self.ttl_minutes = (try? c.decode(Int.self, forKey: .ttl_minutes)) ?? 30
        self.reason = (try? c.decode(String.self, forKey: .reason)) ?? ""
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "pending"
        self.grant_id = (try? c.decode(String.self, forKey: .grant_id)) ?? ""
        self.created_at_ms = (try? c.decode(Int64.self, forKey: .created_at_ms)) ?? 0
        self.decided_at_ms = try? c.decodeIfPresent(Int64.self, forKey: .decided_at_ms)
        self.work_description = (try? c.decode(String.self, forKey: .work_description)) ?? ""
        self.machine_name = (try? c.decode(String.self, forKey: .machine_name)) ?? ""
        self.workspace_root = (try? c.decode(String.self, forKey: .workspace_root)) ?? ""
        self.file_reasons = (try? c.decode([String: String].self, forKey: .file_reasons)) ?? [:]
        self.approved_files = (try? c.decode([String].self, forKey: .approved_files)) ?? []
        self.scope_limits = (try? c.decode(String.self, forKey: .scope_limits)) ?? ""
        self.impact_if_denied = (try? c.decode(String.self, forKey: .impact_if_denied)) ?? ""
        self.more_info_note = (try? c.decode(String.self, forKey: .more_info_note)) ?? ""
    }
}

struct V31FlowcardProjectionDto: Codable, Equatable {
    var workflow_id: String
    var stage_id: String
    var stage_title: String
    var step_id: String
    var step_title: String
    var turn_count: Int
    var state_key: String
    var state_label: String
    var state_tone: String
    var primary_action_key: String
    var primary_action_label: String
    var doing_summary: String
    var achieved_summary: String
    var missing_summary: String
    var problem_summary: String
    var impact_summary: String
    var codex_proposal_summary: String
    var next_user_action: String
    var technical_details: String
    var workflow_commit_eligible: Bool

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.stage_id = (try? c.decode(String.self, forKey: .stage_id)) ?? ""
        self.stage_title = (try? c.decode(String.self, forKey: .stage_title)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.step_title = (try? c.decode(String.self, forKey: .step_title)) ?? ""
        self.turn_count = (try? c.decode(Int.self, forKey: .turn_count)) ?? 0
        self.state_key = (try? c.decode(String.self, forKey: .state_key)) ?? "not_started"
        self.state_label = (try? c.decode(String.self, forKey: .state_label)) ?? "Chưa bắt đầu"
        self.state_tone = (try? c.decode(String.self, forKey: .state_tone)) ?? "gray"
        self.primary_action_key = (try? c.decode(String.self, forKey: .primary_action_key)) ?? ""
        self.primary_action_label = (try? c.decode(String.self, forKey: .primary_action_label)) ?? ""
        self.doing_summary = (try? c.decode(String.self, forKey: .doing_summary)) ?? ""
        self.achieved_summary = (try? c.decode(String.self, forKey: .achieved_summary)) ?? ""
        self.missing_summary = (try? c.decode(String.self, forKey: .missing_summary)) ?? ""
        self.problem_summary = (try? c.decode(String.self, forKey: .problem_summary)) ?? ""
        self.impact_summary = (try? c.decode(String.self, forKey: .impact_summary)) ?? ""
        self.codex_proposal_summary = (try? c.decode(String.self, forKey: .codex_proposal_summary)) ?? ""
        self.next_user_action = (try? c.decode(String.self, forKey: .next_user_action)) ?? ""
        self.technical_details = (try? c.decode(String.self, forKey: .technical_details)) ?? ""
        self.workflow_commit_eligible = (try? c.decode(Bool.self, forKey: .workflow_commit_eligible)) ?? false
    }
}

struct V31ProductOptionDto: Codable, Equatable, Identifiable {
    var option_id: String
    var title: String
    var description: String
    var impact: String
    var recommended: Bool
    var id: String { option_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.option_id = (try? c.decode(String.self, forKey: .option_id)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.description = (try? c.decode(String.self, forKey: .description)) ?? ""
        self.impact = (try? c.decode(String.self, forKey: .impact)) ?? ""
        self.recommended = (try? c.decode(Bool.self, forKey: .recommended)) ?? false
    }
}

struct V31CodexProposalDto: Codable, Equatable, Identifiable {
    var proposal_id: String
    var workflow_id: String
    var stage_id: String
    var step_id: String
    var category_key: String
    var category_label: String
    var is_hypothesis: Bool
    var root_cause_or_hypothesis: String
    var recommended_option: String
    var rationale: String
    var recommended_agent: String
    var required_permissions: [String]
    var proposed_files: [String]
    var impact: String
    var expected_outcome: String
    var resume_condition: String
    var product_options: [V31ProductOptionDto]
    var selected_option_id: String
    var status: String
    var created_at_ms: Int64
    var id: String { proposal_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.proposal_id = (try? c.decode(String.self, forKey: .proposal_id)) ?? ""
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.stage_id = (try? c.decode(String.self, forKey: .stage_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.category_key = (try? c.decode(String.self, forKey: .category_key)) ?? "unknown"
        self.category_label = (try? c.decode(String.self, forKey: .category_label)) ?? ""
        self.is_hypothesis = (try? c.decode(Bool.self, forKey: .is_hypothesis)) ?? false
        self.root_cause_or_hypothesis = (try? c.decode(String.self, forKey: .root_cause_or_hypothesis)) ?? ""
        self.recommended_option = (try? c.decode(String.self, forKey: .recommended_option)) ?? ""
        self.rationale = (try? c.decode(String.self, forKey: .rationale)) ?? ""
        self.recommended_agent = (try? c.decode(String.self, forKey: .recommended_agent)) ?? ""
        self.required_permissions = (try? c.decode([String].self, forKey: .required_permissions)) ?? []
        self.proposed_files = (try? c.decode([String].self, forKey: .proposed_files)) ?? []
        self.impact = (try? c.decode(String.self, forKey: .impact)) ?? ""
        self.expected_outcome = (try? c.decode(String.self, forKey: .expected_outcome)) ?? ""
        self.resume_condition = (try? c.decode(String.self, forKey: .resume_condition)) ?? ""
        self.product_options = (try? c.decode([V31ProductOptionDto].self, forKey: .product_options)) ?? []
        self.selected_option_id = (try? c.decode(String.self, forKey: .selected_option_id)) ?? ""
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "pending"
        self.created_at_ms = (try? c.decode(Int64.self, forKey: .created_at_ms)) ?? 0
    }
}

struct V31QualityFindingDto: Codable, Equatable, Identifiable {
    var finding_id: String
    var category_key: String
    var category_label: String
    var severity: String
    var title: String
    var evidence: String
    var file_path: String
    var impact: String
    var proposed_fix: String
    var confirmed: Bool
    var id: String { finding_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.finding_id = (try? c.decode(String.self, forKey: .finding_id)) ?? ""
        self.category_key = (try? c.decode(String.self, forKey: .category_key)) ?? ""
        self.category_label = (try? c.decode(String.self, forKey: .category_label)) ?? ""
        self.severity = (try? c.decode(String.self, forKey: .severity)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.evidence = (try? c.decode(String.self, forKey: .evidence)) ?? ""
        self.file_path = (try? c.decode(String.self, forKey: .file_path)) ?? ""
        self.impact = (try? c.decode(String.self, forKey: .impact)) ?? ""
        self.proposed_fix = (try? c.decode(String.self, forKey: .proposed_fix)) ?? ""
        self.confirmed = (try? c.decode(Bool.self, forKey: .confirmed)) ?? false
    }
}

struct V31QualityReportDto: Codable, Equatable, Identifiable {
    var report_id: String
    var workflow_id: String
    var stage_id: String
    var step_id: String
    var scope_key: String
    var scope_label: String
    var scope_target: String
    var category_labels: [String]
    var verdict_key: String
    var verdict_label: String
    var verdict_tone: String
    var summary: String
    var findings: [V31QualityFindingDto]
    var needs_reverify: Bool
    var proposed_plan_summary: String
    var source_digests_count: Int
    var created_at_ms: Int64
    var id: String { report_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.report_id = (try? c.decode(String.self, forKey: .report_id)) ?? ""
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.stage_id = (try? c.decode(String.self, forKey: .stage_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.scope_key = (try? c.decode(String.self, forKey: .scope_key)) ?? "step"
        self.scope_label = (try? c.decode(String.self, forKey: .scope_label)) ?? "Bước"
        self.scope_target = (try? c.decode(String.self, forKey: .scope_target)) ?? ""
        self.category_labels = (try? c.decode([String].self, forKey: .category_labels)) ?? []
        self.verdict_key = (try? c.decode(String.self, forKey: .verdict_key)) ?? "not_checked"
        self.verdict_label = (try? c.decode(String.self, forKey: .verdict_label)) ?? "Chưa kiểm tra"
        self.verdict_tone = (try? c.decode(String.self, forKey: .verdict_tone)) ?? "gray"
        self.summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
        self.findings = (try? c.decode([V31QualityFindingDto].self, forKey: .findings)) ?? []
        self.needs_reverify = (try? c.decode(Bool.self, forKey: .needs_reverify)) ?? false
        self.proposed_plan_summary = (try? c.decode(String.self, forKey: .proposed_plan_summary)) ?? ""
        self.source_digests_count = (try? c.decode(Int.self, forKey: .source_digests_count)) ?? 0
        self.created_at_ms = (try? c.decode(Int64.self, forKey: .created_at_ms)) ?? 0
    }
}

struct V31GrantDto: Codable, Equatable, Identifiable {
    var grant_id: String
    var workflow_id: String
    var step_id: String
    var grantee_agent: String
    var grant_kind: String
    var allowed_operations: [String]
    var file_scope: [String]
    var command_spec: String
    var expires_at_ms: Int64
    var status: String
    var id: String { grant_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.grant_id = (try? c.decode(String.self, forKey: .grant_id)) ?? ""
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.grantee_agent = (try? c.decode(String.self, forKey: .grantee_agent)) ?? ""
        self.grant_kind = (try? c.decode(String.self, forKey: .grant_kind)) ?? ""
        self.allowed_operations = (try? c.decode([String].self, forKey: .allowed_operations)) ?? []
        self.file_scope = (try? c.decode([String].self, forKey: .file_scope)) ?? []
        self.command_spec = (try? c.decode(String.self, forKey: .command_spec)) ?? ""
        self.expires_at_ms = (try? c.decode(Int64.self, forKey: .expires_at_ms)) ?? 0
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "expired"
    }
}

struct V31RecoverySessionDto: Codable, Equatable, Identifiable {
    var recovery_session_id: String
    var workflow_id: String
    var step_id: String
    var slot_id: String
    var orchestrator_agent: String
    var required_op: String
    var reason: String
    var grant_id: String
    var native_session_id: String
    var progress_summary: String
    var artifact_paths: [String]
    var status: String
    var returned_summary: String
    var returned_evidence_id: String
    var started_at_ms: Int64
    var finished_at_ms: Int64?
    var id: String { recovery_session_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.recovery_session_id = (try? c.decode(String.self, forKey: .recovery_session_id)) ?? ""
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.slot_id = (try? c.decode(String.self, forKey: .slot_id)) ?? "carbon_orchestrator"
        self.orchestrator_agent = (try? c.decode(String.self, forKey: .orchestrator_agent)) ?? ""
        self.required_op = (try? c.decode(String.self, forKey: .required_op)) ?? ""
        self.reason = (try? c.decode(String.self, forKey: .reason)) ?? ""
        self.grant_id = (try? c.decode(String.self, forKey: .grant_id)) ?? ""
        self.native_session_id = (try? c.decode(String.self, forKey: .native_session_id)) ?? ""
        self.progress_summary = (try? c.decode(String.self, forKey: .progress_summary)) ?? ""
        self.artifact_paths = (try? c.decode([String].self, forKey: .artifact_paths)) ?? []
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "unknown"
        self.returned_summary = (try? c.decode(String.self, forKey: .returned_summary)) ?? ""
        self.returned_evidence_id = (try? c.decode(String.self, forKey: .returned_evidence_id)) ?? ""
        self.started_at_ms = (try? c.decode(Int64.self, forKey: .started_at_ms)) ?? 0
        self.finished_at_ms = try? c.decodeIfPresent(Int64.self, forKey: .finished_at_ms)
    }
}

struct V31EvidenceDto: Codable, Equatable, Identifiable {
    var evidence_id: String
    var workflow_id: String
    var step_id: String
    var agent: String
    var plan_version: Int
    var kind: String
    var title: String
    var source_digests_count: Int
    var content_ref: String
    var created_at_ms: Int64
    var id: String { evidence_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.evidence_id = (try? c.decode(String.self, forKey: .evidence_id)) ?? ""
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.agent = (try? c.decode(String.self, forKey: .agent)) ?? ""
        self.plan_version = (try? c.decode(Int.self, forKey: .plan_version)) ?? 1
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.source_digests_count = (try? c.decode(Int.self, forKey: .source_digests_count)) ?? 0
        self.content_ref = (try? c.decode(String.self, forKey: .content_ref)) ?? ""
        self.created_at_ms = (try? c.decode(Int64.self, forKey: .created_at_ms)) ?? 0
    }
}

struct V31DefectDto: Codable, Equatable, Identifiable {
    var workflow_id: String
    var step_id: String
    var defect_code: String
    var path: String
    var detected_at_sha: String
    var message: String
    var id: String { "\(workflow_id):\(step_id):\(defect_code)" }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.defect_code = (try? c.decode(String.self, forKey: .defect_code)) ?? ""
        self.path = (try? c.decode(String.self, forKey: .path)) ?? ""
        self.detected_at_sha = (try? c.decode(String.self, forKey: .detected_at_sha)) ?? ""
        self.message = (try? c.decode(String.self, forKey: .message)) ?? ""
    }
}

struct V31DiffHunkDto: Codable, Equatable, Identifiable {
    var hunk_id: String
    var path: String
    var owner_workflow_id: String
    var owned_by_task: Bool
    var selected: Bool
    var overlapping: Bool
    var preview: String
    var id: String { hunk_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.hunk_id = (try? c.decode(String.self, forKey: .hunk_id)) ?? ""
        self.path = (try? c.decode(String.self, forKey: .path)) ?? ""
        self.owner_workflow_id = (try? c.decode(String.self, forKey: .owner_workflow_id)) ?? ""
        self.owned_by_task = (try? c.decode(Bool.self, forKey: .owned_by_task)) ?? false
        self.selected = (try? c.decode(Bool.self, forKey: .selected)) ?? false
        self.overlapping = (try? c.decode(Bool.self, forKey: .overlapping)) ?? false
        self.preview = (try? c.decode(String.self, forKey: .preview)) ?? ""
    }
}

struct V31CommitCandidateDto: Codable, Equatable {
    var candidate_id: String
    var workflow_id: String
    var plan_version: Int
    var acceptance_id: String
    var base_head_sha: String
    var commit_message: String
    var model_id: String
    var effort: String
    var candidate_digest: String
    var status: String
    var last_commit_hash: String
    var user_staged_paths: [String]
    var hunks: [V31DiffHunkDto]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.candidate_id = (try? c.decode(String.self, forKey: .candidate_id)) ?? ""
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.plan_version = (try? c.decode(Int.self, forKey: .plan_version)) ?? 1
        self.acceptance_id = (try? c.decode(String.self, forKey: .acceptance_id)) ?? ""
        self.base_head_sha = (try? c.decode(String.self, forKey: .base_head_sha)) ?? ""
        self.commit_message = (try? c.decode(String.self, forKey: .commit_message)) ?? ""
        self.model_id = (try? c.decode(String.self, forKey: .model_id)) ?? "gpt-6-luna"
        self.effort = (try? c.decode(String.self, forKey: .effort)) ?? "low"
        self.candidate_digest = (try? c.decode(String.self, forKey: .candidate_digest)) ?? ""
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "review_ready"
        self.last_commit_hash = (try? c.decode(String.self, forKey: .last_commit_hash)) ?? ""
        self.user_staged_paths = (try? c.decode([String].self, forKey: .user_staged_paths)) ?? []
        self.hunks = (try? c.decode([V31DiffHunkDto].self, forKey: .hunks)) ?? []
    }
}

struct V31FlowcardAnswerDto: Codable, Equatable {
    var workflow_id: String
    var step_id: String
    var kind: String
    var verdict: String
    var text: String
    var created_at_ms: Int64

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.workflow_id = (try? c.decode(String.self, forKey: .workflow_id)) ?? ""
        self.step_id = (try? c.decode(String.self, forKey: .step_id)) ?? ""
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? ""
        self.verdict = (try? c.decode(String.self, forKey: .verdict)) ?? ""
        self.text = (try? c.decode(String.self, forKey: .text)) ?? ""
        self.created_at_ms = (try? c.decode(Int64.self, forKey: .created_at_ms)) ?? 0
    }
}

struct MobileWorkflowsDto: Codable, Equatable {
    var control_state: String
    var control_label: String
    var control_tone: String
    var execution_mode: String
    var execution_mode_label: String
    var is_paused: Bool
    var is_cancelling: Bool
    var action_busy: Bool
    var action_busy_label: String
    var can_run_primary: Bool
    var run_button_label: String
    var active_task_id: String
    var active_task_title: String
    var active_task_state_label: String
    var active_task_state_tone: String
    var completed_steps: Int
    var total_steps: Int
    var workflow_group_title: String
    var created_at_label: String
    var created_at_full_label: String
    var passed_steps_count: Int
    var attention_steps_count: Int
    var reverify_steps_count: Int
    var pending_steps_count: Int
    var attention_step_number: Int
    var attention_task_id: String
    var attention_callout: String
    var original_steps: [MobileOriginalStepDto]
    var banner_kind: String
    var banner_text: String
    var banner: MobileBannerDto?
    var codex_connected_for_mediation: Bool
    var can_accept_existing_targets: Bool
    var can_fast_accept_verified: Bool
    var fast_accept_has_unpassed_cases: Bool
    var fast_accept_warning_note: String
    var tech_accepted: Bool
    var user_accepted: Bool
    var can_vcp_commit: Bool
    var vcp_commit_summary: String
    var tasks: [MobileTaskSummaryDto]
    var active_task_steps: [MobileWorkflowStepDto]
    // V3.1 RC2 fields
    var v31_business_status_label: String
    var v31_business_status_tone: String
    var v31_code_preservation_label: String
    var v31_plan_version: Int
    var v31_acceptance_count: Int
    var v31_grants: [V31GrantDto]
    var v31_permission_requests: [V31PermissionRequestDto]
    var v31_recovery_sessions: [V31RecoverySessionDto]
    var v31_evidence: [V31EvidenceDto]
    var v31_open_defects: [V31DefectDto]
    var v31_commit_candidate: V31CommitCandidateDto?
    var v31_flowcard_answer: V31FlowcardAnswerDto?
    var v31_flowcard_projection: V31FlowcardProjectionDto?
    var v31_codex_proposals: [V31CodexProposalDto]
    var v31_quality_reports: [V31QualityReportDto]
    var v31_luna_runtime_available: Bool
    var v31_workflow_commit_eligible: Bool
    var workflow_acceptance: MobileWorkflowAcceptanceDto?

    init(
        control_state: String,
        control_label: String,
        control_tone: String,
        execution_mode: String,
        execution_mode_label: String,
        is_paused: Bool,
        is_cancelling: Bool,
        action_busy: Bool,
        action_busy_label: String,
        can_run_primary: Bool,
        run_button_label: String,
        active_task_id: String,
        active_task_title: String,
        active_task_state_label: String,
        active_task_state_tone: String,
        completed_steps: Int,
        total_steps: Int,
        workflow_group_title: String = "",
        created_at_label: String = "",
        created_at_full_label: String = "",
        passed_steps_count: Int = 0,
        attention_steps_count: Int = 0,
        reverify_steps_count: Int = 0,
        pending_steps_count: Int = 0,
        attention_step_number: Int = 0,
        attention_task_id: String = "",
        attention_callout: String = "",
        original_steps: [MobileOriginalStepDto] = [],
        banner_kind: String,
        banner_text: String,
        banner: MobileBannerDto? = nil,
        codex_connected_for_mediation: Bool,
        can_accept_existing_targets: Bool,
        can_fast_accept_verified: Bool,
        fast_accept_has_unpassed_cases: Bool = false,
        fast_accept_warning_note: String = "",
        tech_accepted: Bool,
        user_accepted: Bool,
        can_vcp_commit: Bool,
        vcp_commit_summary: String,
        tasks: [MobileTaskSummaryDto],
        active_task_steps: [MobileWorkflowStepDto],
        v31_business_status_label: String = "Chưa chạy",
        v31_business_status_tone: String = "gray",
        v31_code_preservation_label: String = "Chưa commit",
        v31_plan_version: Int = 1,
        v31_acceptance_count: Int = 0,
        v31_grants: [V31GrantDto] = [],
        v31_permission_requests: [V31PermissionRequestDto] = [],
        v31_recovery_sessions: [V31RecoverySessionDto] = [],
        v31_evidence: [V31EvidenceDto] = [],
        v31_open_defects: [V31DefectDto] = [],
        v31_commit_candidate: V31CommitCandidateDto? = nil,
        v31_flowcard_answer: V31FlowcardAnswerDto? = nil,
        v31_flowcard_projection: V31FlowcardProjectionDto? = nil,
        v31_codex_proposals: [V31CodexProposalDto] = [],
        v31_quality_reports: [V31QualityReportDto] = [],
        v31_luna_runtime_available: Bool = false,
        v31_workflow_commit_eligible: Bool = false,
        workflow_acceptance: MobileWorkflowAcceptanceDto? = nil
    ) {
        self.control_state = control_state
        self.control_label = control_label
        self.control_tone = control_tone
        self.execution_mode = execution_mode
        self.execution_mode_label = execution_mode_label
        self.is_paused = is_paused
        self.is_cancelling = is_cancelling
        self.action_busy = action_busy
        self.action_busy_label = action_busy_label
        self.can_run_primary = can_run_primary
        self.run_button_label = run_button_label
        self.active_task_id = active_task_id
        self.active_task_title = active_task_title
        self.active_task_state_label = active_task_state_label
        self.active_task_state_tone = active_task_state_tone
        self.completed_steps = completed_steps
        self.total_steps = total_steps
        self.workflow_group_title = workflow_group_title
        self.created_at_label = created_at_label
        self.created_at_full_label = created_at_full_label
        self.passed_steps_count = passed_steps_count
        self.attention_steps_count = attention_steps_count
        self.reverify_steps_count = reverify_steps_count
        self.pending_steps_count = pending_steps_count
        self.attention_step_number = attention_step_number
        self.attention_task_id = attention_task_id
        self.attention_callout = attention_callout
        self.original_steps = original_steps
        self.banner_kind = banner_kind
        self.banner_text = banner_text
        self.banner = banner
        self.codex_connected_for_mediation = codex_connected_for_mediation
        self.can_accept_existing_targets = can_accept_existing_targets
        self.can_fast_accept_verified = can_fast_accept_verified
        self.fast_accept_has_unpassed_cases = fast_accept_has_unpassed_cases
        self.fast_accept_warning_note = fast_accept_warning_note
        self.tech_accepted = tech_accepted
        self.user_accepted = user_accepted
        self.can_vcp_commit = can_vcp_commit
        self.vcp_commit_summary = vcp_commit_summary
        self.tasks = tasks
        self.active_task_steps = active_task_steps
        self.v31_business_status_label = v31_business_status_label
        self.v31_business_status_tone = v31_business_status_tone
        self.v31_code_preservation_label = v31_code_preservation_label
        self.v31_plan_version = v31_plan_version
        self.v31_acceptance_count = v31_acceptance_count
        self.v31_grants = v31_grants
        self.v31_permission_requests = v31_permission_requests
        self.v31_recovery_sessions = v31_recovery_sessions
        self.v31_evidence = v31_evidence
        self.v31_open_defects = v31_open_defects
        self.v31_commit_candidate = v31_commit_candidate
        self.v31_flowcard_answer = v31_flowcard_answer
        self.v31_flowcard_projection = v31_flowcard_projection
        self.v31_codex_proposals = v31_codex_proposals
        self.v31_quality_reports = v31_quality_reports
        self.v31_luna_runtime_available = v31_luna_runtime_available
        self.v31_workflow_commit_eligible = v31_workflow_commit_eligible
        self.workflow_acceptance = workflow_acceptance
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.control_state = (try? c.decode(String.self, forKey: .control_state)) ?? "idle"
        self.control_label = (try? c.decode(String.self, forKey: .control_label)) ?? "SẴN SÀNG"
        self.control_tone = (try? c.decode(String.self, forKey: .control_tone)) ?? "green"
        self.execution_mode = (try? c.decode(String.self, forKey: .execution_mode)) ?? "manual"
        self.execution_mode_label = (try? c.decode(String.self, forKey: .execution_mode_label)) ?? ""
        self.is_paused = (try? c.decode(Bool.self, forKey: .is_paused)) ?? false
        self.is_cancelling = (try? c.decode(Bool.self, forKey: .is_cancelling)) ?? false
        self.action_busy = (try? c.decode(Bool.self, forKey: .action_busy)) ?? false
        self.action_busy_label = (try? c.decode(String.self, forKey: .action_busy_label)) ?? ""
        self.can_run_primary = (try? c.decode(Bool.self, forKey: .can_run_primary)) ?? false
        self.run_button_label = (try? c.decode(String.self, forKey: .run_button_label)) ?? "▶ Chạy Bước"
        self.active_task_id = (try? c.decode(String.self, forKey: .active_task_id)) ?? ""
        self.active_task_title = (try? c.decode(String.self, forKey: .active_task_title)) ?? ""
        self.active_task_state_label = (try? c.decode(String.self, forKey: .active_task_state_label)) ?? ""
        self.active_task_state_tone = (try? c.decode(String.self, forKey: .active_task_state_tone)) ?? "gray"
        let comp = (try? c.decode(Int.self, forKey: .completed_steps)) ?? 0
        let tot = (try? c.decode(Int.self, forKey: .total_steps)) ?? 0
        self.completed_steps = comp
        self.total_steps = tot
        self.workflow_group_title = (try? c.decode(String.self, forKey: .workflow_group_title)) ?? ""
        self.created_at_label = (try? c.decodeIfPresent(String.self, forKey: .created_at_label)) ?? ""
        self.created_at_full_label = (try? c.decodeIfPresent(String.self, forKey: .created_at_full_label)) ?? ""
        self.passed_steps_count = (try? c.decode(Int.self, forKey: .passed_steps_count)) ?? comp
        self.attention_steps_count = (try? c.decode(Int.self, forKey: .attention_steps_count)) ?? 0
        self.reverify_steps_count = (try? c.decode(Int.self, forKey: .reverify_steps_count)) ?? 0
        self.pending_steps_count = (try? c.decode(Int.self, forKey: .pending_steps_count)) ?? 0
        self.attention_step_number = (try? c.decode(Int.self, forKey: .attention_step_number)) ?? 0
        self.attention_task_id = (try? c.decode(String.self, forKey: .attention_task_id)) ?? ""
        self.attention_callout = (try? c.decode(String.self, forKey: .attention_callout)) ?? ""
        self.original_steps = (try? c.decode([MobileOriginalStepDto].self, forKey: .original_steps)) ?? []
        self.banner_kind = (try? c.decode(String.self, forKey: .banner_kind)) ?? ""
        self.banner_text = (try? c.decode(String.self, forKey: .banner_text)) ?? ""
        self.banner = try? c.decodeIfPresent(MobileBannerDto.self, forKey: .banner)
        self.codex_connected_for_mediation = (try? c.decode(Bool.self, forKey: .codex_connected_for_mediation)) ?? false
        self.can_accept_existing_targets = (try? c.decode(Bool.self, forKey: .can_accept_existing_targets)) ?? false
        self.can_fast_accept_verified = (try? c.decode(Bool.self, forKey: .can_fast_accept_verified)) ?? false
        self.fast_accept_has_unpassed_cases = (try? c.decodeIfPresent(Bool.self, forKey: .fast_accept_has_unpassed_cases)) ?? false
        self.fast_accept_warning_note = (try? c.decodeIfPresent(String.self, forKey: .fast_accept_warning_note)) ?? ""
        self.tech_accepted = (try? c.decode(Bool.self, forKey: .tech_accepted)) ?? false
        self.user_accepted = (try? c.decode(Bool.self, forKey: .user_accepted)) ?? false
        self.can_vcp_commit = (try? c.decode(Bool.self, forKey: .can_vcp_commit)) ?? false
        self.vcp_commit_summary = (try? c.decode(String.self, forKey: .vcp_commit_summary)) ?? ""
        self.tasks = (try? c.decode([MobileTaskSummaryDto].self, forKey: .tasks)) ?? []
        self.active_task_steps = (try? c.decode([MobileWorkflowStepDto].self, forKey: .active_task_steps)) ?? []
        self.v31_business_status_label = (try? c.decode(String.self, forKey: .v31_business_status_label)) ?? "Chưa chạy"
        self.v31_business_status_tone = (try? c.decode(String.self, forKey: .v31_business_status_tone)) ?? "gray"
        self.v31_code_preservation_label = (try? c.decode(String.self, forKey: .v31_code_preservation_label)) ?? "Chưa commit"
        self.v31_plan_version = (try? c.decode(Int.self, forKey: .v31_plan_version)) ?? 1
        self.v31_acceptance_count = (try? c.decode(Int.self, forKey: .v31_acceptance_count)) ?? 0
        self.v31_grants = (try? c.decode([V31GrantDto].self, forKey: .v31_grants)) ?? []
        self.v31_permission_requests = (try? c.decode([V31PermissionRequestDto].self, forKey: .v31_permission_requests)) ?? []
        self.v31_recovery_sessions = (try? c.decode([V31RecoverySessionDto].self, forKey: .v31_recovery_sessions)) ?? []
        self.v31_evidence = (try? c.decode([V31EvidenceDto].self, forKey: .v31_evidence)) ?? []
        self.v31_open_defects = (try? c.decode([V31DefectDto].self, forKey: .v31_open_defects)) ?? []
        self.v31_commit_candidate = try? c.decodeIfPresent(V31CommitCandidateDto.self, forKey: .v31_commit_candidate)
        self.v31_flowcard_answer = try? c.decodeIfPresent(V31FlowcardAnswerDto.self, forKey: .v31_flowcard_answer)
        self.v31_flowcard_projection = try? c.decodeIfPresent(V31FlowcardProjectionDto.self, forKey: .v31_flowcard_projection)
        self.v31_codex_proposals = (try? c.decode([V31CodexProposalDto].self, forKey: .v31_codex_proposals)) ?? []
        self.v31_quality_reports = (try? c.decode([V31QualityReportDto].self, forKey: .v31_quality_reports)) ?? []
        self.v31_luna_runtime_available = (try? c.decode(Bool.self, forKey: .v31_luna_runtime_available)) ?? false
        self.v31_workflow_commit_eligible = (try? c.decode(Bool.self, forKey: .v31_workflow_commit_eligible)) ?? false
        self.workflow_acceptance = try? c.decodeIfPresent(MobileWorkflowAcceptanceDto.self, forKey: .workflow_acceptance)
    }

    static let empty = MobileWorkflowsDto(
        control_state: "idle",
        control_label: "SẴN SÀNG",
        control_tone: "green",
        execution_mode: "manual",
        execution_mode_label: "Chạy Từng Bước",
        is_paused: false,
        is_cancelling: false,
        action_busy: false,
        action_busy_label: "",
        can_run_primary: false,
        run_button_label: "▶ Chạy Bước",
        active_task_id: "",
        active_task_title: "Chưa có quy trình đang chọn",
        active_task_state_label: "Sẵn sàng",
        active_task_state_tone: "gray",
        completed_steps: 0,
        total_steps: 0,
        banner_kind: "",
        banner_text: "",
        codex_connected_for_mediation: false,
        can_accept_existing_targets: false,
        can_fast_accept_verified: false,
        tech_accepted: false,
        user_accepted: false,
        can_vcp_commit: false,
        vcp_commit_summary: "",
        tasks: [],
        active_task_steps: []
    )
}

struct MobileAcceptanceVideoOptionDto: Codable, Equatable, Identifiable {
    var video_id: String
    var label: String
    var path_hint: String
    var id: String { video_id }
}

struct MobileWorkflowAcceptanceDto: Codable, Equatable {
    var visible: Bool
    var root_task_id: String
    var last_step_task_id: String
    var acceptance_mode: String
    var scenario_vi: String
    var selected_video_id: String
    var video_options: [MobileAcceptanceVideoOptionDto]
    var status: String
    var active_slot_label: String
    var progress_line: String
    var report_markdown: String
    var verdict_summary_vi: String
    var evidence_files_count: Int
    var tested_video_label: String
    var updated_at_label: String
    var user_accepted: Bool

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.visible = (try? c.decodeIfPresent(Bool.self, forKey: .visible)) ?? false
        self.root_task_id = (try? c.decodeIfPresent(String.self, forKey: .root_task_id)) ?? ""
        self.last_step_task_id = (try? c.decodeIfPresent(String.self, forKey: .last_step_task_id)) ?? ""
        self.acceptance_mode = (try? c.decodeIfPresent(String.self, forKey: .acceptance_mode)) ?? "no_dev"
        self.scenario_vi = (try? c.decodeIfPresent(String.self, forKey: .scenario_vi)) ?? ""
        self.selected_video_id = (try? c.decodeIfPresent(String.self, forKey: .selected_video_id)) ?? "v0_0000"
        self.video_options = (try? c.decodeIfPresent([MobileAcceptanceVideoOptionDto].self, forKey: .video_options)) ?? []
        self.status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? "idle"
        self.active_slot_label = (try? c.decodeIfPresent(String.self, forKey: .active_slot_label)) ?? "Carbon"
        self.progress_line = (try? c.decodeIfPresent(String.self, forKey: .progress_line)) ?? ""
        self.report_markdown = (try? c.decodeIfPresent(String.self, forKey: .report_markdown)) ?? ""
        self.verdict_summary_vi = (try? c.decodeIfPresent(String.self, forKey: .verdict_summary_vi)) ?? ""
        self.evidence_files_count = (try? c.decodeIfPresent(Int.self, forKey: .evidence_files_count)) ?? 0
        self.tested_video_label = (try? c.decodeIfPresent(String.self, forKey: .tested_video_label)) ?? ""
        self.updated_at_label = (try? c.decodeIfPresent(String.self, forKey: .updated_at_label)) ?? ""
        self.user_accepted = (try? c.decodeIfPresent(Bool.self, forKey: .user_accepted)) ?? false
    }
}

struct MobileTaskSummaryDto: Codable, Equatable, Identifiable {
    var task_id: String
    var project_id: String
    var title: String
    var objective: String
    var state: String
    var state_label: String
    var state_tone: String
    var target_paths: [String]
    var completed_steps: Int
    var total_steps: Int
    var created_at: String
    var updated_at: String
    var technical_accepted: Bool
    var user_accepted: Bool
    var blocker_reason: String
    var executor_slot: String
    var verifier_slot: String
    var created_at_label: String
    var created_at_full_label: String
    var display_title: String

    var id: String { task_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.task_id = (try? c.decode(String.self, forKey: .task_id)) ?? ""
        self.project_id = (try? c.decode(String.self, forKey: .project_id)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.objective = (try? c.decode(String.self, forKey: .objective)) ?? ""
        self.state = (try? c.decode(String.self, forKey: .state)) ?? ""
        self.state_label = (try? c.decode(String.self, forKey: .state_label)) ?? ""
        self.state_tone = (try? c.decode(String.self, forKey: .state_tone)) ?? "gray"
        self.target_paths = (try? c.decode([String].self, forKey: .target_paths)) ?? []
        self.completed_steps = (try? c.decode(Int.self, forKey: .completed_steps)) ?? 0
        self.total_steps = (try? c.decode(Int.self, forKey: .total_steps)) ?? 0
        self.created_at = (try? c.decode(String.self, forKey: .created_at)) ?? ""
        self.updated_at = (try? c.decode(String.self, forKey: .updated_at)) ?? ""
        self.technical_accepted = (try? c.decode(Bool.self, forKey: .technical_accepted)) ?? false
        self.user_accepted = (try? c.decode(Bool.self, forKey: .user_accepted)) ?? false
        self.blocker_reason = (try? c.decode(String.self, forKey: .blocker_reason)) ?? ""
        self.executor_slot = (try? c.decode(String.self, forKey: .executor_slot)) ?? ""
        self.verifier_slot = (try? c.decode(String.self, forKey: .verifier_slot)) ?? ""
        self.created_at_label = (try? c.decodeIfPresent(String.self, forKey: .created_at_label)) ?? ""
        self.created_at_full_label = (try? c.decodeIfPresent(String.self, forKey: .created_at_full_label)) ?? ""
        self.display_title = (try? c.decodeIfPresent(String.self, forKey: .display_title)) ?? ""
    }
}

struct MobileWorkflowStepDto: Codable, Equatable, Identifiable {
    var operation_id: String
    var sequence_order: Int
    var kind_label: String
    var slot_id: String
    var slot_name: String
    var state: String
    var state_label: String
    var state_tone: String
    var complexity: String
    var model_tier: String
    var effort: String
    var routing_rationale: String
    var objective_summary: String
    var target_paths: [String]
    var gate_summary: String
    var gates_passed: Int
    var gates_total: Int
    var gate_blocker: String
    var evidence_text: String
    var evidence_key: String
    var translated_evidence_vi: String
    var is_translating: Bool
    var translation_error: String
    var prompt_text: String
    var prompt_truncated: Bool
    var assembly_mode: String
    var can_retry: Bool

    var id: String { operation_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let opId = (try? c.decode(String.self, forKey: .operation_id)) ?? ""
        self.operation_id = opId
        self.sequence_order = (try? c.decode(Int.self, forKey: .sequence_order)) ?? 1
        self.kind_label = (try? c.decode(String.self, forKey: .kind_label)) ?? ""
        self.slot_id = (try? c.decode(String.self, forKey: .slot_id)) ?? ""
        self.slot_name = (try? c.decode(String.self, forKey: .slot_name)) ?? ""
        self.state = (try? c.decode(String.self, forKey: .state)) ?? "queued"
        self.state_label = (try? c.decode(String.self, forKey: .state_label)) ?? ""
        self.state_tone = (try? c.decode(String.self, forKey: .state_tone)) ?? "gray"
        self.complexity = (try? c.decode(String.self, forKey: .complexity)) ?? "CX2"
        self.model_tier = (try? c.decode(String.self, forKey: .model_tier)) ?? ""
        self.effort = (try? c.decode(String.self, forKey: .effort)) ?? ""
        self.routing_rationale = (try? c.decode(String.self, forKey: .routing_rationale)) ?? ""
        self.objective_summary = (try? c.decode(String.self, forKey: .objective_summary)) ?? ""
        self.target_paths = (try? c.decode([String].self, forKey: .target_paths)) ?? []
        self.gate_summary = (try? c.decode(String.self, forKey: .gate_summary)) ?? ""
        self.gates_passed = (try? c.decode(Int.self, forKey: .gates_passed)) ?? 0
        self.gates_total = (try? c.decode(Int.self, forKey: .gates_total)) ?? 7
        self.gate_blocker = (try? c.decode(String.self, forKey: .gate_blocker)) ?? ""
        self.evidence_text = (try? c.decode(String.self, forKey: .evidence_text)) ?? ""
        self.evidence_key = (try? c.decode(String.self, forKey: .evidence_key)) ?? "ev:\(opId)"
        self.translated_evidence_vi = (try? c.decode(String.self, forKey: .translated_evidence_vi)) ?? ""
        self.is_translating = (try? c.decode(Bool.self, forKey: .is_translating)) ?? false
        self.translation_error = (try? c.decode(String.self, forKey: .translation_error)) ?? ""
        self.prompt_text = (try? c.decode(String.self, forKey: .prompt_text)) ?? ""
        self.prompt_truncated = (try? c.decode(Bool.self, forKey: .prompt_truncated)) ?? false
        self.assembly_mode = (try? c.decode(String.self, forKey: .assembly_mode)) ?? "PAM01"
        self.can_retry = (try? c.decode(Bool.self, forKey: .can_retry)) ?? false
    }
}

struct MobileGovernanceDto: Codable, Equatable {
    var rules: [MobileGovernanceRuleDto]
    var approvals: [MobileGovernanceApprovalDto]
    var ownerships: [MobileOwnershipDto]
}

struct MobileGovernanceRuleDto: Codable, Equatable, Identifiable {
    var rule_id: String
    var tier: String
    var effect: String
    var summary: String

    var id: String { rule_id }
}

struct MobileGovernanceApprovalDto: Codable, Equatable, Identifiable {
    var approval_id: String
    var slot_id: String
    var slot_name: String
    var action_kind: String
    var scope: String
    var status: String
    var task_id: String
    var workspace_path: String
    var rationale: String
    var created_at: String

    var id: String { approval_id }
}

struct MobileOwnershipDto: Codable, Equatable, Identifiable {
    var ownership_id: String
    var holder_slot: String
    var task_id: String
    var mode: String
    var state: String
    var path_scope: [String]

    var id: String { ownership_id }
}

struct MobileBudgetDto: Codable, Equatable, Identifiable {
    var key: String
    var label: String
    var used: Int
    var limit: Int
    var default_limit: Int
    var can_reset_used: Bool

    var id: String { key }
}

struct MobileArtifactDto: Codable, Equatable, Identifiable {
    var artifact_id: String
    var project_id: String
    var task_id: String
    var operation_id: String
    var category: String
    var artifact_type: String
    var title: String
    var producer_slot: String
    var validity_status: String
    var location_ref: String
    var summary_md: String
    var translation_key: String
    var translated_vi: String
    var is_translating: Bool
    var translation_error: String
    var updated_at: String

    var id: String { artifact_id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let aid = (try? c.decode(String.self, forKey: .artifact_id)) ?? ""
        self.artifact_id = aid
        self.project_id = (try? c.decode(String.self, forKey: .project_id)) ?? ""
        self.task_id = (try? c.decode(String.self, forKey: .task_id)) ?? ""
        self.operation_id = (try? c.decode(String.self, forKey: .operation_id)) ?? ""
        self.category = (try? c.decode(String.self, forKey: .category)) ?? ""
        self.artifact_type = (try? c.decode(String.self, forKey: .artifact_type)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.producer_slot = (try? c.decode(String.self, forKey: .producer_slot)) ?? ""
        self.validity_status = (try? c.decode(String.self, forKey: .validity_status)) ?? ""
        self.location_ref = (try? c.decode(String.self, forKey: .location_ref)) ?? ""
        self.summary_md = (try? c.decode(String.self, forKey: .summary_md)) ?? ""
        self.translation_key = (try? c.decode(String.self, forKey: .translation_key)) ?? "art:\(aid)"
        self.translated_vi = (try? c.decode(String.self, forKey: .translated_vi)) ?? ""
        self.is_translating = (try? c.decode(Bool.self, forKey: .is_translating)) ?? false
        self.translation_error = (try? c.decode(String.self, forKey: .translation_error)) ?? ""
        self.updated_at = (try? c.decode(String.self, forKey: .updated_at)) ?? ""
    }
}

struct MobileSettingsDto: Codable, Equatable {
    var language: String
    var startup_behavior: String
    var auto_save_layout: Bool
    var notifications_enabled: Bool
    var sound_notifications_enabled: Bool
    var default_workspace_path: String
    var keep_logs_days: String
    var workflow_layout_style: String
    var auto_sequence_highlight: Bool
    var notify_on_handoff: Bool
    var confirm_external_commands: Bool
    var confirm_dependency_changes: Bool
    var vcp_local_commit_enabled: Bool
    var diagnostics_level: String
    var bridge_docs_enabled: Bool
    var bridge_docs_folder: String
    var bridge_docs_auto_gitignore: Bool
    var gitignore_status_label: String
    var gitignore_status_tone: String
    var exported_plans_count: Int
    var evidence_handover_max_bytes: Int
    var reassessment_failure_threshold: Int
    var translator_idle_timeout_secs: Int
    var toast_duration_secs: Int
    var max_retained_journal_rows: Int
    var warning_text: String
    var state_db_path: String
    var tailscale_ip: String
    var mobile_sync_port: Int
    var mobile_paired_count: Int
    var mobile_ntfy_enabled: Bool
    var mobile_ntfy_server: String
    var mobile_ntfy_topic: String
    var codex_cli_status: String
    var codex_cli_version: String
    var agy_cli_status: String
    var agy_cli_version: String

    static let empty = MobileSettingsDto(
        language: "vi",
        startup_behavior: "restore",
        auto_save_layout: true,
        notifications_enabled: true,
        sound_notifications_enabled: true,
        default_workspace_path: "",
        keep_logs_days: "30d",
        workflow_layout_style: "horizontal",
        auto_sequence_highlight: true,
        notify_on_handoff: true,
        confirm_external_commands: true,
        confirm_dependency_changes: true,
        vcp_local_commit_enabled: false,
        diagnostics_level: "standard",
        bridge_docs_enabled: true,
        bridge_docs_folder: ".bridge",
        bridge_docs_auto_gitignore: true,
        gitignore_status_label: "",
        gitignore_status_tone: "gray",
        exported_plans_count: 0,
        evidence_handover_max_bytes: 3600,
        reassessment_failure_threshold: 2,
        translator_idle_timeout_secs: 180,
        toast_duration_secs: 6,
        max_retained_journal_rows: 2000,
        warning_text: "",
        state_db_path: "",
        tailscale_ip: "",
        mobile_sync_port: 47821,
        mobile_paired_count: 0,
        mobile_ntfy_enabled: false,
        mobile_ntfy_server: "https://ntfy.sh",
        mobile_ntfy_topic: "",
        codex_cli_status: "Chưa kết nối",
        codex_cli_version: "",
        agy_cli_status: "Chưa kết nối",
        agy_cli_version: ""
    )
}
