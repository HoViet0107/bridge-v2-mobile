import SwiftUI

// MARK: - Phase 3: Agents Overview & Details (12 -> 13A/13B -> 14 -> 15)

struct AgentsView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var navPath: [String] = []

    private var mainSlotOrder: [String] { ["codex", "hydrogen", "neon", "carbon", "flexible"] }

    private var mainSlots: [MobileSlotDto] {
        var out: [MobileSlotDto] = []
        for id in mainSlotOrder {
            if let found = store.state.slots.first(where: { $0.slot_id.lowercased() == id }) {
                out.append(found)
            }
        }
        for s in store.state.slots {
            let sid = s.slot_id.lowercased()
            if sid != "agent6" && sid != "neon_orchestrator" && sid != "carbon_orchestrator" && !mainSlotOrder.contains(sid) {
                out.append(s)
            }
        }
        return out
    }

    private var orchestratorSlots: [MobileSlotDto] {
        store.state.slots.filter {
            let sid = $0.slot_id.lowercased()
            return sid == "neon_orchestrator" || sid == "carbon_orchestrator" || $0.is_orchestrator
        }
    }

    private var agent6Slot: MobileSlotDto? {
        store.state.slots.first(where: { $0.slot_id.lowercased() == "agent6" || $0.slot_id.lowercased() == "agent_6" })
    }

    private var pendingApprovals: [MobileGovernanceApprovalDto] {
        store.state.governance.approvals.filter { $0.status == "pending" }
    }

    private var slotsNeedingAttention: [MobileSlotDto] {
        store.state.slots.filter {
            $0.needs_unknown_ack || $0.needs_ownership_reconcile || $0.pending_approval_count > 0 || !$0.error.isEmpty
        }
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            VStack(spacing: 0) {
                TopSyncHeaderBar(store: store)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Đặc vụ")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                Text("5 Slot chính, 2 Orchestrator phục hồi & Agent 6")
                                    .font(.system(size: 13))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            }
                            Spacer()
                            StatusPill(text: "\(store.state.slots.filter { $0.is_connected }.count)/\(max(store.state.slots.count, 8)) online", tone: "blue", showDot: true)
                        }

                        // Top Alert Banner for Pending Approvals / Recovery Issues (12)
                        if !slotsNeedingAttention.isEmpty || !pendingApprovals.isEmpty {
                            BridgeCard(background: BridgeTheme.amberSoft, border: BridgeTheme.amberBorder) {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(BridgeTheme.amber)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("\(pendingApprovals.count + slotsNeedingAttention.count) vấn đề cần xác nhận hoặc cấp quyền")
                                            .font(.system(size: 13.5, weight: .bold))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                        Text("Kiểm tra trạng thái Unknown, khóa ghi thư mục hoặc yêu cầu cấp quyền bên dưới.")
                                            .font(.system(size: 12))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                    }
                                }
                                if let firstSlot = slotsNeedingAttention.first {
                                    Button {
                                        BridgeTheme.tapLight()
                                        store.selectedAgentSlotId = firstSlot.slot_id
                                        navPath = [firstSlot.slot_id]
                                    } label: {
                                        Text("Kiểm tra ngay \(firstSlot.display_name) ›")
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if store.endpoint == nil {
                            BridgeEmptyStateCard(
                                icon: "qrcode.viewfinder",
                                title: "Chưa kết nối với Bridge PC",
                                message: "Quét QR trên PC để quản lý kết nối, đổi phiên và theo dõi hạn mức các Agent.",
                                actionLabel: "Ghép nối ngay"
                            ) {
                                store.showPairingSheet = true
                            }
                        } else {
                            // 5 Main Operational Slots (12)
                            VStack(alignment: .leading, spacing: 8) {
                                Text("5 Slot phối hợp chính")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                    .padding(.horizontal, 2)

                                ForEach(mainSlots) { slot in
                                    AgentSlotSummaryRowCard(slot: slot, ownershipCount: ownershipCount(for: slot.slot_id)) {
                                        BridgeTheme.tapLight()
                                        store.selectedAgentSlotId = slot.slot_id
                                        navPath = [slot.slot_id]
                                    }
                                }
                            }

                            // Dedicated V3.1 Recovery Orchestrators Section (07 & 08)
                            if !orchestratorSlots.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Đặc vụ điều phối phục hồi (Orchestrator · 07–08)")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255))
                                        .padding(.horizontal, 2)

                                    ForEach(orchestratorSlots) { orch in
                                        AgentSlotSummaryRowCard(slot: orch, ownershipCount: ownershipCount(for: orch.slot_id)) {
                                            BridgeTheme.tapLight()
                                            store.selectedAgentSlotId = orch.slot_id
                                            navPath = [orch.slot_id]
                                        }
                                    }
                                }
                            }

                            // Separated Agent 6 Standalone Card (12)
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Agent phụ trợ ngoài luồng chính")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                    .padding(.horizontal, 2)

                                if let a6 = agent6Slot {
                                    AgentSlotSummaryRowCard(slot: a6, ownershipCount: ownershipCount(for: a6.slot_id)) {
                                        BridgeTheme.tapLight()
                                        store.selectedAgentSlotId = a6.slot_id
                                        navPath = [a6.slot_id]
                                    }
                                } else {
                                    BridgeCard(background: BridgeTheme.bgSurface) {
                                        HStack(spacing: 10) {
                                            Circle()
                                                .fill(BridgeTheme.slotAccent("agent6").bg)
                                                .frame(width: 40, height: 40)
                                                .overlay(
                                                    Image(systemName: "cpu")
                                                        .foregroundColor(BridgeTheme.slotAccent("agent6").fg)
                                                )
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Agent 6 · Slot 06")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .foregroundColor(BridgeTheme.textPrimary)
                                                Text("Chỉ hoạt động bên trong Quy trình · Chưa khởi tạo trên phiên hiện tại")
                                                    .font(.system(size: 12))
                                                    .foregroundColor(BridgeTheme.textSecondary)
                                            }
                                        }
                                    }
                                }
                            }

                            // Dual AI Quotas Card (15)
                            dualQuotasCard

                            // Governance & Write Permission Approvals Deck
                            governanceApprovalsCard
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }
                .background(BridgeTheme.bgCanvas)
                .refreshable {
                    await store.forceFullRefresh()
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: String.self) { slotId in
                AgentSlotDetailView(store: store, slotId: slotId)
            }
        }
    }

    private func ownershipCount(for slotId: String) -> Int {
        store.state.governance.ownerships.filter { $0.holder_slot.caseInsensitiveCompare(slotId) == .orderedSame }.count
    }

    @ViewBuilder
    private var dualQuotasCard: some View {
        let q = store.state.quotas
        BridgeCard(background: BridgeTheme.bgSurface) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hạn mức 2 gói AI (15)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                    Text("Codex Pro & AGY Ultra · Cập nhật từ Bridge PC")
                        .font(.system(size: 12))
                        .foregroundColor(BridgeTheme.textSecondary)
                }
                Spacer()
                BusyActionButton(
                    title: "Làm mới",
                    icon: "arrow.clockwise",
                    style: .outline,
                    isBusy: q.refreshing || store.isActionBusy("refresh_quotas"),
                    fullWidth: false
                ) {
                    store.dispatchCommand(busyKey: "refresh_quotas", action: "refresh_quotas")
                }
            }

            Divider().overlay(BridgeTheme.borderSubtle)

            QuotaTierBlock(
                providerName: "Codex Pro",
                pct5h: q.codex_5h_pct,
                pctWk: q.codex_wk_pct,
                summary: q.codex_summary,
                accentColor: BridgeTheme.primaryBlue
            )

            QuotaTierBlock(
                providerName: "AGY Ultra",
                pct5h: q.agy_5h_pct,
                pctWk: q.agy_wk_pct,
                summary: q.agy_summary,
                accentColor: BridgeTheme.purple
            )
        }
    }

    @ViewBuilder
    private var governanceApprovalsCard: some View {
        let wf = store.state.workflows
        let needsTaskWrite = wf.banner_kind == "write_permission" || wf.control_state == "awaiting_write_approval"
        let needsBlockedResolution = wf.control_state == "blocked" || wf.control_state == "awaiting_codex_mediation"

        if needsTaskWrite || needsBlockedResolution || !pendingApprovals.isEmpty {
            BridgeCard(background: BridgeTheme.bgSurface, border: BridgeTheme.amberBorder) {
                Text("Phê duyệt & Quyền ghi")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)

                if needsTaskWrite {
                    BusyActionButton(
                        title: "Cấp quyền ghi cho quy trình \(wf.active_task_id)",
                        icon: "lock.open.fill",
                        style: .emerald,
                        isBusy: store.isActionBusy("ag_grant_task_write"),
                        isEnabled: !wf.action_busy,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "ag_grant_task_write",
                            action: "approve_task_write",
                            payload: ["task_id": .string(wf.active_task_id)]
                        )
                    }
                } else if needsBlockedResolution {
                    HStack(spacing: 8) {
                        BusyActionButton(
                            title: "Nhờ Codex Duyệt",
                            busyTitle: "Codex đang duyệt...",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("ag_codex_da2"),
                            isEnabled: wf.codex_connected_for_mediation && !wf.action_busy,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "ag_codex_da2",
                                action: "resolve_via_codex",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }

                        BusyActionButton(
                            title: "Cấp quyền (1 lần)",
                            style: .emerald,
                            isBusy: store.isActionBusy("ag_grant_once"),
                            isEnabled: !wf.action_busy,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "ag_grant_once",
                                action: "user_grant_and_rerun",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }
                }

                ForEach(pendingApprovals) { apr in
                    VStack(alignment: .leading, spacing: 7) {
                        Text("\(apr.slot_name) · \(apr.action_kind) (\(apr.scope))")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        Text(apr.rationale)
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textSecondary)
                        let anyAprBusy = store.isActionBusy("apr_\(apr.approval_id)") || store.isActionBusy("rej_\(apr.approval_id)")
                        HStack(spacing: 8) {
                            BusyActionButton(
                                title: "Phê duyệt",
                                icon: "checkmark",
                                style: .emerald,
                                isBusy: store.isActionBusy("apr_\(apr.approval_id)"),
                                isEnabled: !anyAprBusy,
                                fullWidth: true
                            ) {
                                store.dispatchCommand(
                                    busyKey: "apr_\(apr.approval_id)",
                                    action: "decide_approval",
                                    payload: [
                                        "approval_id": .string(apr.approval_id),
                                        "decision": .string("approve")
                                    ]
                                )
                            }
                            BusyActionButton(
                                title: "Từ chối",
                                style: .outline,
                                isBusy: store.isActionBusy("rej_\(apr.approval_id)"),
                                isEnabled: !anyAprBusy,
                                fullWidth: true
                            ) {
                                store.dispatchCommand(
                                    busyKey: "rej_\(apr.approval_id)",
                                    action: "decide_approval",
                                    payload: [
                                        "approval_id": .string(apr.approval_id),
                                        "decision": .string("reject")
                                    ]
                                )
                            }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.bgSubtle))
                }
            }
        }
    }
}

private struct AgentSlotSummaryRowCard: View {
    let slot: MobileSlotDto
    let ownershipCount: Int
    let onTap: () -> Void

    var body: some View {
        let meta = BridgeTheme.slotIdentity(slot.slot_id, displayName: slot.display_name, roleLabel: slot.role_label)
        let hasIssue = slot.needs_unknown_ack || slot.needs_ownership_reconcile || !slot.error.isEmpty || slot.pending_approval_count > 0

        Button(action: onTap) {
            BridgeCard(
                background: BridgeTheme.bgSurface,
                border: hasIssue ? BridgeTheme.amberBorder : BridgeTheme.borderSubtle
            ) {
                HStack(alignment: .top, spacing: 11) {
                    Circle()
                        .fill(meta.bg)
                        .frame(width: 44, height: 44)
                        .overlay(
                            Image(systemName: meta.symbol)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(meta.fg)
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("\(meta.shortName) · Slot \(meta.slotNumber)")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                            Spacer(minLength: 4)
                            StatusPill(
                                text: slot.is_connecting ? "Đang nối..." : (slot.is_connected ? "Đã kết nối" : "Ngắt kết nối"),
                                tone: slot.is_connecting ? "amber" : (slot.is_connected ? "green" : "gray"),
                                showDot: true
                            )
                        }

                        Text(meta.isWorkflowOnly ? "Chỉ hoạt động bên trong Quy trình · \(slot.model_label)" : "\(meta.roleLabel) · \(slot.model_label)")
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .lineLimit(1)

                        if !slot.selected_session_title.isEmpty || !slot.selected_session_id.isEmpty {
                            Text("Phiên: \(slot.selected_session_title.isEmpty ? slot.selected_session_id : slot.selected_session_title)")
                                .font(.system(size: 11.5))
                                .foregroundColor(BridgeTheme.textMuted)
                                .lineLimit(1)
                        }

                        HStack(spacing: 6) {
                            if slot.is_busy {
                                StatusPill(text: "Đang thực thi", tone: "blue", showDot: true)
                            }
                            if slot.needs_unknown_ack {
                                StatusPill(text: "Unknown cần xác nhận", tone: "amber", showDot: false)
                            }
                            if slot.needs_ownership_reconcile {
                                StatusPill(text: "Cần đối soát khóa ghi", tone: "amber", showDot: false)
                            }
                            if ownershipCount > 0 {
                                StatusPill(text: "Đang giữ \(ownershipCount) khóa", tone: "blue", showDot: false)
                            }
                        }
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(BridgeTheme.textMuted)
                        .padding(.top, 12)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct QuotaTierBlock: View {
    let providerName: String
    let pct5h: Int
    let pctWk: Int
    let summary: String
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(providerName)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                Spacer()
                Text(summary)
                    .font(.system(size: 11.5))
                    .foregroundColor(BridgeTheme.textSecondary)
            }

            HStack(spacing: 12) {
                QuotaMiniBar(label: "Cửa sổ 5 giờ", pct: pct5h, accentColor: accentColor)
                QuotaMiniBar(label: "Theo tuần", pct: pctWk, accentColor: accentColor)
            }
        }
    }
}

private struct QuotaMiniBar: View {
    let label: String
    let pct: Int
    let accentColor: Color

    var body: some View {
        let valid = pct >= 0
        let clamped = max(0, min(pct, 100))
        let fillColor: Color = clamped >= 85 ? BridgeTheme.dangerRed : (clamped >= 65 ? BridgeTheme.amber : accentColor)

        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BridgeTheme.textSecondary)
                Spacer()
                Text(valid ? "\(clamped)%" : "N/A")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(valid ? BridgeTheme.textPrimary : BridgeTheme.textMuted)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(BridgeTheme.bgSubtle)
                    if valid {
                        Capsule()
                            .fill(fillColor)
                            .frame(width: max(4, geo.size.width * CGFloat(clamped) / 100.0))
                    }
                }
            }
            .frame(height: 6)
        }
    }
}

// MARK: - 13A / 13B Agent Slot Detail View (Hides Tab Bar)

struct AgentSlotDetailView: View {
    @ObservedObject var store: MobileSyncStore
    let slotId: String
    @Environment(\.dismiss) private var dismiss

    @State private var showSessionPicker: Bool = false
    @State private var showNewSessionPrompt: Bool = false
    @State private var newSessionLabel: String = ""

    private var currentSlot: MobileSlotDto? {
        store.state.slots.first(where: { $0.slot_id.lowercased() == slotId.lowercased() })
    }

    var body: some View {
        VStack(spacing: 0) {
            // Custom Sub-Header
            HStack(spacing: 10) {
                Button {
                    BridgeTheme.tapLight()
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Quay lại")
                            .font(.system(size: 15, weight: .medium))
                    }
                    .foregroundColor(BridgeTheme.primaryBlue)
                    .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)

                if let slot = currentSlot {
                    let meta = BridgeTheme.slotIdentity(slot.slot_id, displayName: slot.display_name, roleLabel: slot.role_label)
                    Text("\(meta.shortName) · Slot \(meta.slotNumber)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(BridgeTheme.bgSurface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(BridgeTheme.borderSubtle).frame(height: 1)
            }

            if let slot = currentSlot {
                let meta = BridgeTheme.slotIdentity(slot.slot_id, displayName: slot.display_name, roleLabel: slot.role_label)
                let connecting = slot.is_connecting || store.isActionBusy("conn_\(slot.slot_id)") || store.isActionBusy("new_sess_\(slot.slot_id)")
                let busy = slot.is_busy || connecting || store.state.workflows.action_busy

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Identity & Connection Card (13A)
                        BridgeCard(background: BridgeTheme.bgSurface) {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(meta.bg)
                                    .frame(width: 48, height: 48)
                                    .overlay(
                                        Image(systemName: meta.symbol)
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundColor(meta.fg)
                                    )
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(meta.shortName) · Slot \(meta.slotNumber)")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                    Text(meta.isWorkflowOnly ? "Phiên Hydrogen ngoài quy trình · Chỉ đọc" : "\(meta.roleLabel) · \(slot.model_label)")
                                        .font(.system(size: 12.5))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                }
                                Spacer()
                                StatusPill(
                                    text: connecting ? "Đang nối..." : (slot.is_connected ? "Đã kết nối" : "Ngắt kết nối"),
                                    tone: connecting ? "amber" : (slot.is_connected ? "green" : "gray"),
                                    showDot: true
                                )
                            }

                            if slot.is_orchestrator {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Khả năng Runtime & Khôi phục phiên (Orchestrator)")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundColor(Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255))
                                    if !slot.runtime_capabilities_label.isEmpty {
                                        Text(slot.runtime_capabilities_label)
                                            .font(.system(size: 11))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                    }
                                    if !slot.active_recovery_session_id.isEmpty {
                                        Text("Phiên phục hồi: \(slot.active_recovery_session_id) · \(slot.active_recovery_workflow_id)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                    }
                                    HStack(spacing: 10) {
                                        if slot.selected_session_id.isEmpty {
                                            Button("+ Tạo & kết nối phiên") {
                                                store.dispatchCommand(
                                                    busyKey: "new_sess_\(slot.slot_id)",
                                                    action: "create_new_session",
                                                    payload: ["slot_id": .string(slot.slot_id)]
                                                )
                                            }
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundColor(Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255))
                                            .disabled(connecting || busy || !store.isConnectedToPc)
                                        } else {
                                            Button("Khôi phục phiên") {
                                                store.dispatchCommand(
                                                    busyKey: "reconn_\(slot.slot_id)",
                                                    action: "reconnect_slot",
                                                    payload: ["slot_id": .string(slot.slot_id)]
                                                )
                                            }
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundColor(Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255))
                                            .disabled(connecting || busy || !store.isConnectedToPc)
                                        }
                                        Button("Mở lịch sử Orchestrator") {
                                            store.navigateToOrchestratorHistory(slotId: slot.slot_id)
                                        }
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundColor(BridgeTheme.primaryBlue)
                                        if !slot.active_recovery_workflow_id.isEmpty {
                                            Button("Về Flowcard") {
                                                store.navigateToWorkflowStep(slot.active_recovery_workflow_id)
                                            }
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(BridgeTheme.amber)
                                        }
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 9).fill(Color(red: 240 / 255, green: 253 / 255, blue: 250 / 255)))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(red: 153 / 255, green: 246 / 255, blue: 228 / 255), lineWidth: 1))
                            }

                            if !slot.current_assignment.isEmpty {
                                Text("Nhiệm vụ hiện tại: \(slot.current_assignment)")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                    .padding(9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.bgSubtle))
                            }

                            if connecting {
                                HStack(spacing: 8) {
                                    BusyActionButton(title: "Đang kết nối...", style: .outline, isBusy: true, isEnabled: false, fullWidth: true) {}
                                    BusyActionButton(title: "Hủy kết nối", style: .danger, isBusy: store.isActionBusy("disc_\(slot.slot_id)"), fullWidth: true) {
                                        store.cancelLocalAndRemote(
                                            busyKey: "conn_\(slot.slot_id)",
                                            remoteCancelAction: "disconnect_slot",
                                            payload: ["slot_id": .string(slot.slot_id)]
                                        )
                                    }
                                }
                            } else if slot.is_connected {
                                HStack(spacing: 8) {
                                    BusyActionButton(title: "Mở hội thoại", icon: "bubble.left.and.bubble.right", style: .primaryBlue, fullWidth: true) {
                                        store.selectedChannel = slot.slot_id
                                        store.selectedTab = 0
                                    }
                                    BusyActionButton(title: "Ngắt kết nối", style: .outline, isBusy: store.isActionBusy("disc_\(slot.slot_id)"), isEnabled: !busy, fullWidth: true) {
                                        store.dispatchCommand(
                                            busyKey: "disc_\(slot.slot_id)",
                                            action: "disconnect_slot",
                                            payload: ["slot_id": .string(slot.slot_id)]
                                        )
                                    }
                                }
                            } else {
                                BusyActionButton(
                                    title: slot.selected_session_id.isEmpty
                                        ? (slot.is_orchestrator ? "+ Tạo & kết nối phiên Orchestrator" : "Chọn phiên để kết nối")
                                        : "Kết nối phiên hiện tại",
                                    icon: slot.selected_session_id.isEmpty && slot.is_orchestrator ? "plus.circle.fill" : "bolt.horizontal.fill",
                                    style: .primaryBlue,
                                    isBusy: connecting,
                                    isEnabled: !busy && store.isConnectedToPc,
                                    fullWidth: true
                                ) {
                                    if slot.selected_session_id.isEmpty {
                                        if slot.is_orchestrator {
                                            store.dispatchCommand(
                                                busyKey: "new_sess_\(slot.slot_id)",
                                                action: "create_new_session",
                                                payload: ["slot_id": .string(slot.slot_id)]
                                            )
                                        } else {
                                            showSessionPicker = true
                                        }
                                    } else {
                                        store.dispatchCommand(
                                            busyKey: "conn_\(slot.slot_id)",
                                            action: "connect_slot",
                                            payload: ["slot_id": .string(slot.slot_id)]
                                        )
                                    }
                                }
                            }
                        }

                        // Session Card (14)
                        BridgeCard(background: BridgeTheme.bgSurface) {
                            Text("Phiên làm việc (14)")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)

                            if !slot.selected_session_title.isEmpty || !slot.selected_session_id.isEmpty {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(slot.selected_session_title.isEmpty ? "Phiên chưa đặt tên" : slot.selected_session_title)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                    Text(slot.selected_session_id)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundColor(BridgeTheme.textMuted)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.bgSubtle))
                            } else {
                                Text("Chưa gắn phiên nào cho Slot này.")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(BridgeTheme.textMuted)
                            }

                            HStack(spacing: 8) {
                                BusyActionButton(title: "+ Tạo phiên sạch mới", style: .outline, isEnabled: !busy, fullWidth: true) {
                                    showNewSessionPrompt = true
                                }
                                BusyActionButton(title: "Chọn phiên khác...", style: .outline, isEnabled: !busy, fullWidth: true) {
                                    showSessionPicker = true
                                }
                            }
                        }

                        // Recovery & Flexible Controls (13B)
                        if slot.needs_unknown_ack || slot.needs_ownership_reconcile || slot.slot_id == "flexible" || !slot.error.isEmpty {
                            BridgeCard(background: BridgeTheme.amberSoft, border: BridgeTheme.amberBorder) {
                                Text("Khôi phục & Đối soát trạng thái (13B)")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)

                                if !slot.error.isEmpty {
                                    Text("⚠️ \(slot.error)")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(BridgeTheme.dangerRed)
                                }

                                if slot.needs_unknown_ack {
                                    BusyActionButton(title: "✓ Xác nhận đã đối soát Unknown", style: .amber, isBusy: store.isActionBusy("ack_\(slot.slot_id)"), fullWidth: true) {
                                        store.dispatchCommand(
                                            busyKey: "ack_\(slot.slot_id)",
                                            action: "acknowledge_unknown",
                                            payload: ["slot_id": .string(slot.slot_id)]
                                        )
                                    }
                                }

                                if slot.needs_ownership_reconcile {
                                    BusyActionButton(title: "🔓 Đối soát khóa ghi thư mục", busyTitle: "Đang đối soát...", style: .amber, isBusy: store.isActionBusy("rec_own_\(slot.slot_id)"), fullWidth: true) {
                                        store.dispatchCommand(
                                            busyKey: "rec_own_\(slot.slot_id)",
                                            action: "reconcile_ownership",
                                            payload: ["slot_id": .string(slot.slot_id)]
                                        )
                                    }
                                }

                                if slot.slot_id == "flexible" {
                                    BusyActionButton(title: "Xóa ngữ cảnh Slot Linh hoạt", style: .outline, isBusy: store.isActionBusy("clear_flex"), isEnabled: !busy, fullWidth: true) {
                                        store.dispatchCommand(busyKey: "clear_flex", action: "clear_flexible_context")
                                    }
                                }
                            }
                        }

                        // Active Write Ownerships held by this slot
                        let held = store.state.governance.ownerships.filter { $0.holder_slot.caseInsensitiveCompare(slot.slot_id) == .orderedSame }
                        if !held.isEmpty {
                            BridgeCard(background: BridgeTheme.bgSurface) {
                                Text("Khóa ghi đang nắm giữ (\(held.count))")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                ForEach(held) { ow in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("\(ow.task_id) · \(ow.mode) (\(ow.state))")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                        Text(ow.path_scope.joined(separator: ", "))
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                    }
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSubtle))
                                }
                            }
                        }
                    }
                    .padding(14)
                }
                .background(BridgeTheme.bgCanvas)
                .sheet(isPresented: $showSessionPicker) {
                    MobileSessionPickerSheet(store: store, slot: slot)
                }
                .alert("Tạo phiên mới cho \(meta.shortName)", isPresented: $showNewSessionPrompt) {
                    TextField("Nhãn phiên (tuỳ chọn)", text: $newSessionLabel)
                    Button("Hủy", role: .cancel) { newSessionLabel = "" }
                    Button("Tạo & Kết nối") {
                        let label = newSessionLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                        newSessionLabel = ""
                        store.dispatchCommand(
                            busyKey: "new_sess_\(slot.slot_id)",
                            action: "create_new_session",
                            payload: [
                                "slot_id": .string(slot.slot_id),
                                "custom_label": .string(label)
                            ]
                        )
                    }
                } message: {
                    Text("Bridge V2 tự gắn nhãn Slot/Model cố định vào phiên mới để không nhầm lẫn ngữ cảnh.")
                }
            } else {
                BridgeEmptyStateCard(
                    icon: "person.crop.circle.badge.questionmark",
                    title: "Không tìm thấy thông tin Slot",
                    message: "Kéo làm mới ở màn hình Đặc vụ để đồng bộ trạng thái Slot mới nhất."
                )
                .padding(14)
                Spacer()
            }
        }
        .background(BridgeTheme.bgCanvas)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - 14 / 27 Session Picker Sheet (With Preview Info Before Bind)

struct MobileSessionPickerSheet: View {
    @ObservedObject var store: MobileSyncStore
    let slot: MobileSlotDto
    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""
    @State private var previewSession: MobileSessionItemDto? = nil

    private var availableSessions: [MobileSessionItemDto] {
        let base = slot.provider.lowercased() == "codex"
            ? store.state.discovered_sessions.codex_sessions
            : store.state.discovered_sessions.agy_sessions
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return base.filter {
            q.isEmpty
                || $0.title.lowercased().contains(q)
                || $0.session_id.lowercased().contains(q)
                || $0.cwd.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let prev = previewSession {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Xem trước phiên đã chọn")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                            Spacer()
                            Button("Đóng xem trước") { previewSession = nil }
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(prev.title.isEmpty ? prev.session_id : prev.title)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        if !prev.cwd.isEmpty {
                            Text("Thư mục: \(prev.cwd)")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(BridgeTheme.textSecondary)
                        }
                        Text("Cập nhật: \(prev.updated_at) · ID: \(prev.session_id)")
                            .font(.system(size: 11))
                            .foregroundColor(BridgeTheme.textMuted)
                    }
                    .padding(12)
                    .background(BridgeTheme.primaryBlueSoft)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(BridgeTheme.primaryBlueBorder).frame(height: 1)
                    }
                }

                List(availableSessions) { sess in
                    let ownedElsewhere = !sess.assigned_slot.isEmpty && sess.assigned_slot != slot.slot_id
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(sess.title.isEmpty ? sess.session_id : sess.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(ownedElsewhere ? BridgeTheme.textMuted : BridgeTheme.textPrimary)
                            Text(ownedElsewhere ? "Đang gắn ở \(sess.assigned_slot)" : sess.updated_at)
                                .font(.system(size: 11.5))
                                .foregroundColor(ownedElsewhere ? BridgeTheme.amber : BridgeTheme.textMuted)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            previewSession = sess
                        }

                        Spacer()

                        Button {
                            store.dispatchCommand(
                                busyKey: "fav_\(sess.session_id)",
                                action: "toggle_favorite_session",
                                payload: [
                                    "provider": .string(sess.provider),
                                    "session_id": .string(sess.session_id),
                                    "title": .string(sess.title)
                                ]
                            )
                        } label: {
                            Image(systemName: sess.is_favorite ? "star.fill" : "star")
                                .foregroundColor(sess.is_favorite ? BridgeTheme.amber : BridgeTheme.textMuted)
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(.plain)

                        Button("Kết nối") {
                            store.dispatchCommand(
                                busyKey: "bind_\(slot.slot_id)",
                                action: "bind_existing_session",
                                payload: [
                                    "slot_id": .string(slot.slot_id),
                                    "session_id": .string(sess.session_id)
                                ]
                            )
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(ownedElsewhere || !sess.is_available)
                    }
                }
                .listStyle(.plain)
                .searchable(text: $searchText, prompt: "Tìm tên, ID phiên hoặc thư mục...")
            }
            .navigationTitle("Chọn phiên · \(slot.display_name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        store.dispatchCommand(
                            busyKey: "refresh_sess_\(slot.provider)",
                            action: "refresh_sessions",
                            payload: ["provider": .string(slot.provider)]
                        )
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Phase 3: .bridge/ Artifacts Library & Readers (16 -> 17 -> 18)

struct ArtifactsView: View {
    enum ValidityFilter: String, CaseIterable {
        case all = "Tất cả"
        case valid = "Hợp lệ"
        case pending = "Chờ cập nhật"
        case expired = "Hết hiệu lực"
    }

    @ObservedObject var store: MobileSyncStore
    @State private var searchQuery: String = ""
    @State private var validityFilter: ValidityFilter = .all
    @State private var selectedCategory: String = "Tất cả"
    @State private var navPath: [String] = []

    private var categories: [String] {
        var seen = Set<String>()
        var out = ["Tất cả"]
        for art in store.state.artifacts where !art.category.isEmpty {
            if seen.insert(art.category).inserted {
                out.append(art.category)
            }
        }
        return out
    }

    private var filteredArtifacts: [MobileArtifactDto] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.state.artifacts.filter { art in
            if selectedCategory != "Tất cả" && art.category != selectedCategory {
                return false
            }
            let vp = BridgeTheme.artifactValidityPalette(art.validity_status)
            let matchesValidity: Bool = {
                switch validityFilter {
                case .all: return true
                case .valid: return vp.fg == BridgeTheme.emerald
                case .pending: return vp.fg == BridgeTheme.amber
                case .expired: return vp.fg == BridgeTheme.dangerRed
                }
            }()
            guard matchesValidity else { return false }
            if q.isEmpty { return true }
            return art.title.lowercased().contains(q)
                || art.location_ref.lowercased().contains(q)
                || art.task_id.lowercased().contains(q)
                || art.producer_slot.lowercased().contains(q)
                || art.summary_md.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            VStack(spacing: 0) {
                TopSyncHeaderBar(store: store)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Thành phẩm")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                Text("Tài liệu .bridge/ & báo cáo kiểm chứng")
                                    .font(.system(size: 13))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            }
                            Spacer()
                            BusyActionButton(
                                title: "Đồng bộ tài liệu",
                                icon: "arrow.clockwise",
                                style: .outline,
                                isBusy: store.isActionBusy("sync_docs_art"),
                                fullWidth: false
                            ) {
                                store.dispatchCommand(busyKey: "sync_docs_art", action: "sync_bridge_docs")
                            }
                        }

                        BridgeSearchField(placeholder: "Tìm tên tài liệu, TASK hoặc đường dẫn .bridge/...", text: $searchQuery)

                        // Validity Filter Chips (Uses Color Domain 3: Document Validity)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ValidityFilter.allCases, id: \.self) { vf in
                                    let active = (validityFilter == vf)
                                    Button {
                                        BridgeTheme.tapLight()
                                        validityFilter = vf
                                    } label: {
                                        Text(vf.rawValue)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(active ? .white : BridgeTheme.textSecondary)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 6)
                                            .frame(minHeight: 34)
                                            .background(Capsule().fill(active ? BridgeTheme.primaryBlue : BridgeTheme.bgSurface))
                                            .overlay(Capsule().stroke(active ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if categories.count > 1 {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(categories, id: \.self) { cat in
                                        let active = (selectedCategory == cat)
                                        Button {
                                            BridgeTheme.tapLight()
                                            selectedCategory = cat
                                        } label: {
                                            Text(cat)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundColor(active ? BridgeTheme.primaryBlue : BridgeTheme.textSecondary)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(Capsule().fill(active ? BridgeTheme.primaryBlueSoft : BridgeTheme.bgSubtle))
                                                .overlay(Capsule().stroke(active ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        if store.endpoint == nil {
                            BridgeEmptyStateCard(
                                icon: "qrcode.viewfinder",
                                title: "Chưa kết nối với Bridge PC",
                                message: "Quét QR trên PC để mở thư mục tài liệu .bridge/ và báo cáo kiểm chứng.",
                                actionLabel: "Ghép nối ngay"
                            ) {
                                store.showPairingSheet = true
                            }
                        } else if filteredArtifacts.isEmpty {
                            BridgeEmptyStateCard(
                                icon: "doc.text.magnifyingglass",
                                title: store.state.artifacts.isEmpty ? "Chưa có tài liệu .bridge/" : "Không tìm thấy tài liệu khớp",
                                message: store.state.artifacts.isEmpty
                                    ? "Bấm 'Đồng bộ tài liệu' để cập nhật chỉ mục mới nhất từ PC."
                                    : "Thử đổi từ khóa tìm kiếm hoặc bộ lọc hiệu lực.",
                                actionLabel: store.state.artifacts.isEmpty ? "Đồng bộ ngay" : "Xóa bộ lọc"
                            ) {
                                if store.state.artifacts.isEmpty {
                                    store.dispatchCommand(busyKey: "sync_docs_art", action: "sync_bridge_docs")
                                } else {
                                    searchQuery = ""
                                    validityFilter = .all
                                    selectedCategory = "Tất cả"
                                }
                            }
                        } else {
                            VStack(spacing: 10) {
                                ForEach(filteredArtifacts) { art in
                                    ArtifactSummaryRowCard(art: art) {
                                        BridgeTheme.tapLight()
                                        navPath = [art.artifact_id]
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }
                .background(BridgeTheme.bgCanvas)
                .refreshable {
                    await store.forceFullRefresh()
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: String.self) { artifactId in
                ArtifactReaderDetailView(store: store, artifactId: artifactId)
            }
        }
    }
}

private struct ArtifactSummaryRowCard: View {
    let art: MobileArtifactDto
    let onTap: () -> Void

    var body: some View {
        let vp = BridgeTheme.artifactValidityPalette(art.validity_status)

        Button(action: onTap) {
            BridgeCard(background: BridgeTheme.bgSurface) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(art.title.isEmpty ? art.artifact_id : art.title)
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                            .multilineTextAlignment(.leading)
                        if !art.location_ref.isEmpty {
                            Text(art.location_ref)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(BridgeTheme.textMuted)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    // Fixed P0 A14: Dynamic Domain 3 Document Validity Badge (no hardcoded green!)
                    Text(vp.label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(vp.fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(vp.bg))
                        .overlay(Capsule().stroke(vp.border, lineWidth: 1))
                }

                HStack(spacing: 8) {
                    if !art.category.isEmpty {
                        StatusPill(text: art.category, tone: "blue", showDot: false)
                    }
                    if !art.producer_slot.isEmpty {
                        SlotIdentityChip(slotId: art.producer_slot)
                    }
                    if !art.task_id.isEmpty {
                        Text(art.task_id)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(BridgeTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(BridgeTheme.textMuted)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 17 / 18 Artifact Markdown & Carbon Verification Report Reader (Hides Tab Bar)

struct ArtifactReaderDetailView: View {
    @ObservedObject var store: MobileSyncStore
    let artifactId: String
    @Environment(\.dismiss) private var dismiss

    @State private var fullMarkdownContent: String? = nil
    @State private var loadingDetail: Bool = false
    @State private var showTranslated: Bool = false

    private var art: MobileArtifactDto? {
        store.state.artifacts.first(where: { $0.artifact_id == artifactId })
    }

    private func isCarbonVerificationReport(_ art: MobileArtifactDto) -> Bool {
        let p = art.producer_slot.lowercased()
        let t = art.artifact_type.lowercased()
        let c = art.category.lowercased()
        let title = art.title.lowercased()
        return p == "carbon" || t.contains("verif") || t.contains("report") || c.contains("kiểm chứng") || title.contains("kiểm chứng")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    BridgeTheme.tapLight()
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Quay lại")
                            .font(.system(size: 15, weight: .medium))
                    }
                    .foregroundColor(BridgeTheme.primaryBlue)
                    .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)

                if let art {
                    Text(art.title.isEmpty ? "Chi tiết tài liệu" : art.title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                        .lineLimit(1)
                }

                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(BridgeTheme.bgSurface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(BridgeTheme.borderSubtle).frame(height: 1)
            }

            if let art {
                let vp = BridgeTheme.artifactValidityPalette(art.validity_status)
                let rawDoc = (fullMarkdownContent?.isEmpty == false) ? fullMarkdownContent! : art.summary_md
                let displayedDoc = (showTranslated && !art.translated_vi.isEmpty) ? art.translated_vi : rawDoc

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Metadata Header Card
                        BridgeCard(background: BridgeTheme.bgSurface) {
                            HStack(alignment: .top, spacing: 8) {
                                Text(art.title.isEmpty ? art.artifact_id : art.title)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                Spacer()
                                Text(vp.label)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(vp.fg)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(vp.bg))
                                    .overlay(Capsule().stroke(vp.border, lineWidth: 1))
                            }

                            if !art.location_ref.isEmpty {
                                Text(art.location_ref)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                    .textSelection(.enabled)
                            }

                            HStack(spacing: 8) {
                                if !art.producer_slot.isEmpty {
                                    SlotIdentityChip(slotId: art.producer_slot)
                                }
                                if !art.updated_at.isEmpty {
                                    Text("Cập nhật: \(art.updated_at)")
                                        .font(.system(size: 11.5))
                                        .foregroundColor(BridgeTheme.textMuted)
                                }
                            }
                        }

                        // 18: Explicit Separation Callout for Carbon Verification Reports vs Final DA3 Acceptance
                        if isCarbonVerificationReport(art) {
                            BridgeCard(background: BridgeTheme.primaryBlueSoft, border: BridgeTheme.primaryBlueBorder) {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "checkmark.shield.fill")
                                        .font(.system(size: 16))
                                        .foregroundColor(BridgeTheme.primaryBlue)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Báo cáo kiểm chứng kỹ thuật độc lập (18)")
                                            .font(.system(size: 13.5, weight: .bold))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                        Text("Kết quả PASS từ Carbon xác nhận bằng chứng kỹ thuật, tách biệt với cổng Nghiệm thu cuối cùng (DA3) của bạn trong tab Quy trình.")
                                            .font(.system(size: 12))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                    }
                                }
                                if !art.task_id.isEmpty {
                                    Button {
                                        BridgeTheme.tapLight()
                                        store.navigateToWorkflowStep(art.task_id)
                                    } label: {
                                        Text("Mở Quy trình \(art.task_id) để xem bước & nghiệm thu ›")
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Toolbar Actions (Copy + Translate)
                        HStack(spacing: 8) {
                            BusyActionButton(
                                title: "Chép nội dung",
                                icon: "doc.on.doc",
                                style: .outline,
                                fullWidth: true
                            ) {
                                store.copyToClipboard(displayedDoc)
                            }

                            let trKey = art.translation_key
                            if !trKey.isEmpty && !rawDoc.isEmpty {
                                BusyActionButton(
                                    title: art.translated_vi.isEmpty ? "Dịch tiếng Việt" : (showTranslated ? "Xem bản gốc" : "Xem bản dịch"),
                                    icon: "globe",
                                    style: .primaryBlue,
                                    isBusy: art.is_translating || store.isActionBusy("tr_art_\(art.artifact_id)"),
                                    fullWidth: true
                                ) {
                                    if !art.translated_vi.isEmpty {
                                        showTranslated.toggle()
                                    } else {
                                        showTranslated = true
                                        store.dispatchCommand(
                                            busyKey: "tr_art_\(art.artifact_id)",
                                            action: "translate_text",
                                            payload: [
                                                "source_key": .string(trKey),
                                                "text": .string(rawDoc)
                                            ]
                                        )
                                    }
                                }
                            }
                        }

                        // Main Style 3B Document Content (17)
                        BridgeCard(background: BridgeTheme.bgSurface) {
                            if loadingDetail && rawDoc.isEmpty {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("Đang tải đầy đủ tài liệu từ PC...")
                                        .font(.system(size: 13))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                }
                            } else if displayedDoc.isEmpty {
                                Text("Tài liệu này chưa có nội dung xem trước.")
                                    .font(.system(size: 13))
                                    .foregroundColor(BridgeTheme.textMuted)
                            } else {
                                Style3BFormattedDocumentView(
                                    store: store,
                                    documentId: "art_reader_\(art.artifact_id)_\(showTranslated ? "vi" : "raw")",
                                    rawText: displayedDoc
                                )
                            }
                        }
                    }
                    .padding(14)
                }
                .background(BridgeTheme.bgCanvas)
                .onAppear {
                    fetchFullArtifactDetailIfNeeded(art)
                }
            } else {
                BridgeEmptyStateCard(
                    icon: "doc.questionmark",
                    title: "Không tìm thấy tài liệu",
                    message: "Tài liệu có thể đã bị gỡ hoặc vừa thay đổi sau khi đồng bộ lại chỉ mục."
                )
                .padding(14)
                Spacer()
            }
        }
        .background(BridgeTheme.bgCanvas)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
    }

    private func fetchFullArtifactDetailIfNeeded(_ art: MobileArtifactDto) {
        guard !loadingDetail else { return }
        loadingDetail = true
        store.dispatchCommand(
            busyKey: "art_det_\(art.artifact_id)",
            action: "read_artifact_detail",
            payload: ["artifact_id": .string(art.artifact_id)]
        ) { resp in
            loadingDetail = false
            if let fullMd = resp.resolvedArtifactContentMd, !fullMd.isEmpty {
                fullMarkdownContent = fullMd
            }
        }
    }
}
