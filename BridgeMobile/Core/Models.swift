import Foundation

// MARK: - Connection & Pairing Models

struct PairingQRPayload: Equatable, Codable {
    var host: String
    var port: Int
    var nonce: String
    var pin: String
    var pcName: String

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
        let port = Int(items["port"] ?? "47821") ?? 47821
        let nonce = items["nonce"] ?? ""
        let pin = (items["pin"] ?? "").replacingOccurrences(of: "-", with: "")
        let pc = items["pc"] ?? "Windows PC"
        return PairingQRPayload(host: host, port: port, nonce: nonce, pin: pin, pcName: pc)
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

    var httpBaseURL: String {
        "http://\(host):\(port)"
    }

    var wsBaseURL: String {
        "ws://\(host):\(port)"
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
    var tailscale_ip: String?
    var port: Int?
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
    }
}

struct CommandRequestDto: Codable {
    var client_action_id: String
    var action: String
    var payload: [String: JSONValue]
}

struct CommandResponseDto: Codable {
    var ok: Bool
    var client_action_id: String?
    var message: String?
    var error: String?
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
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? c.decode(Int.self) {
            self = .int(i)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .int(let i): try c.encode(i)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        }
    }
}

// MARK: - Complete Authoritative Bridge V2 State Projection (`1:1` with Windows PC)

struct MobileSyncStateDto: Codable, Equatable {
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

    static let empty = MobileSyncStateDto(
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
    var steps_summary: [String]
    var is_valid: Bool
    var validation_warning: String
    var linked_task_id: String
    var is_approving: Bool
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
    var status: String
    var status_text: String
    var streaming: Bool
    var created_at_ms: Int64
    var plan_card: MobilePlanCardDto?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(UInt64.self, forKey: .id)) ?? 0
        let uid = (try? c.decode(String.self, forKey: .message_uid)) ?? UUID().uuidString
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
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "completed"
        self.status_text = (try? c.decode(String.self, forKey: .status_text)) ?? ""
        self.streaming = (try? c.decode(Bool.self, forKey: .streaming)) ?? false
        self.created_at_ms = (try? c.decode(Int64.self, forKey: .created_at_ms)) ?? 0
        self.plan_card = try? c.decodeIfPresent(MobilePlanCardDto.self, forKey: .plan_card)
    }
}

struct MobileSlotDto: Codable, Equatable, Identifiable {
    var slot_id: String          // "codex" | "hydrogen" | "neon" | "carbon" | "flexible"
    var slot_number: String      // "01" .. "05"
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

    var id: String { slot_id }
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
    var banner_kind: String
    var banner_text: String
    var codex_connected_for_mediation: Bool
    var can_accept_existing_targets: Bool
    var can_fast_accept_verified: Bool
    var tech_accepted: Bool
    var user_accepted: Bool
    var can_vcp_commit: Bool
    var vcp_commit_summary: String
    var tasks: [MobileTaskSummaryDto]
    var active_task_steps: [MobileWorkflowStepDto]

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

    var id: String { task_id }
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
    var prompt_text: String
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
        self.prompt_text = (try? c.decode(String.self, forKey: .prompt_text)) ?? ""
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
