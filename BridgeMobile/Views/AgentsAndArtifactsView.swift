import SwiftUI

struct AgentsView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var showSessionPicker: Bool = false
    @State private var showNewSessionPrompt: Bool = false
    @State private var newSessionLabel: String = ""

    private let slotTabs: [(id: String, label: String)] = [
        ("codex", "Codex"),
        ("hydrogen", "Hydrogen"),
        ("neon", "Neon"),
        ("carbon", "Carbon"),
        ("flexible", "Flex"),
        ("agent6", "Agent 6")
    ]

    private var currentSlot: MobileSlotDto? {
        if let found = store.state.slots.first(where: { $0.slot_id == store.selectedAgentSlotId }) {
            return found
        }
        return store.selectedAgentSlotId == "agent6" ? nil : store.state.slots.first
    }

    private var pendingApprovals: [MobileGovernanceApprovalDto] {
        store.state.governance.approvals.filter {
            let st = $0.status.lowercased()
            return st == "pending" || st == "waiting for approval"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TopSyncHeaderBar(store: store)
            Divider().overlay(BridgeTheme.borderSubtle)

            // 6-Slot Selector Pills (`Codex · Hydrogen · Neon · Carbon · Flex · Agent 6`)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(slotTabs, id: \.id) { tab in
                        let selected = store.selectedAgentSlotId == tab.id
                        Button {
                            Haptics.tapLight()
                            store.selectedAgentSlotId = tab.id
                        } label: {
                            Text(tab.label)
                                .font(.system(size: 13, weight: selected ? .bold : .medium))
                                .foregroundStyle(selected ? .white : BridgeTheme.textSecondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(selected ? BridgeTheme.primaryBlue : BridgeTheme.bgSubtle)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(selected ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
            }
            .background(BridgeTheme.bgSurface)

            Divider().overlay(BridgeTheme.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let slot = currentSlot {
                        slotDetailCard(slot)
                    } else if store.selectedAgentSlotId == "agent6" && !store.state.slots.isEmpty {
                        BridgeCard {
                            HStack(spacing: 8) {
                                Text("Agent 6 · Phụ trợ Độc lập (Hydrogen)")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(BridgeTheme.slotAccent("agent6").fg)
                                Spacer()
                                StatusPill(text: "Chưa đồng bộ Slot 06", tone: "amber")
                            }
                            Text("Phiên bản Bridge V2 trên PC chưa gửi trạng thái Slot 06 (Agent 6). Hãy mở bản Bridge V2 Windows mới nhất có hỗ trợ Agent 6 rồi kéo xuống để đồng bộ lại.")
                                .font(.system(size: 13))
                                .foregroundStyle(BridgeTheme.textSecondary)
                        }
                    } else {
                        BridgeCard {
                            Text("Chưa đồng bộ thông tin 6 Slot từ PC")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                            Text("Hãy ghép đôi Tailscale với ứng dụng Bridge V2 trên Windows để quản lý 6 Slot Đặc vụ.")
                                .font(.system(size: 13))
                                .foregroundStyle(BridgeTheme.textSecondary)
                        }
                    }

                    // Live Dual `5h & Tuần` Quota Card (`Codex Pro` & `Google AI Ultra`)
                    dualQuotaCard

                    // Pending Write Approvals Card (`Phê duyệt Quyền ghi`)
                    approvalSectionCard
                }
                .padding(14)
            }
            .background(BridgeTheme.bgShell)
            .refreshable {
                await store.forceFullRefresh()
            }
        }
        .sheet(isPresented: $showSessionPicker) {
            if let slot = currentSlot {
                MobileSessionPickerSheet(store: store, slot: slot)
                    .presentationDetents([.fraction(0.78), .large])
            }
        }
        .alert("Tạo phiên sạch mới (\(currentSlot?.display_name ?? ""))", isPresented: $showNewSessionPrompt) {
            TextField("Nhãn phiên tùy chọn (VD: GPU OCR 02-A)", text: $newSessionLabel)
            Button("Hủy", role: .cancel) {
                newSessionLabel = ""
            }
            Button("Tạo & Kết nối") {
                guard let slot = currentSlot else { return }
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
    }

    @ViewBuilder
    private func slotDetailCard(_ slot: MobileSlotDto) -> some View {
        let connecting = slot.is_connecting || store.isActionBusy("conn_\(slot.slot_id)") || store.isActionBusy("new_sess_\(slot.slot_id)")
        let busy = slot.is_busy || connecting || store.state.workflows.action_busy
        let isAgent6 = slot.slot_id == "agent6"
        let roleText = isAgent6 ? "Phụ trợ Độc lập · Ngoài quy trình" : slot.role_label

        BridgeCard {
            HStack {
                Text("\(slot.display_name) · Slot \(slot.slot_number) (\(roleText))")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isAgent6 ? BridgeTheme.slotAccent("agent6").fg : BridgeTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                StatusPill(
                    text: connecting ? "Đang kết nối..." : (slot.is_connected ? "Đã kết nối" : "Ngắt kết nối"),
                    tone: connecting ? "amber" : (slot.is_connected ? "green" : "gray")
                )
            }

            if !slot.selected_session_title.isEmpty || !slot.selected_session_id.isEmpty {
                Text("Phiên: \(slot.selected_session_title.isEmpty ? slot.selected_session_id : slot.selected_session_title)")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(BridgeTheme.textSecondary)
            }

            // Stage 4A `< 16ms` Busy-Lock Connection Controls + Red `⏹ Hủy kết nối` Abort!
            if connecting {
                HStack(spacing: 8) {
                    BusyActionButton(
                        title: "Đang kết nối...",
                        busyTitle: "Đang kết nối...",
                        style: .outline,
                        isBusy: true,
                        isEnabled: false,
                        fullWidth: true
                    ) {}

                    BusyActionButton(
                        title: "⏹ Hủy kết nối",
                        busyTitle: "Đang hủy...",
                        style: .danger,
                        isBusy: store.isActionBusy("disc_\(slot.slot_id)"),
                        fullWidth: true
                    ) {
                        store.cancelLocalAndRemote(
                            busyKey: "conn_\(slot.slot_id)",
                            remoteCancelAction: "disconnect_slot",
                            payload: ["slot_id": .string(slot.slot_id)]
                        )
                    }
                }
            } else if slot.is_connected {
                HStack(spacing: 8) {
                    BusyActionButton(
                        title: "Mở khung Chat",
                        icon: "bubble.left.and.bubble.right",
                        style: .primaryBlue,
                        fullWidth: true
                    ) {
                        store.selectedChannel = slot.slot_id
                        store.selectedTab = 0
                    }

                    BusyActionButton(
                        title: "Ngắt kết nối",
                        style: .outline,
                        isBusy: store.isActionBusy("disc_\(slot.slot_id)"),
                        isEnabled: !busy,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "disc_\(slot.slot_id)",
                            action: "disconnect_slot",
                            payload: ["slot_id": .string(slot.slot_id)]
                        )
                    }
                }
            } else {
                BusyActionButton(
                    title: slot.selected_session_id.isEmpty ? "Chọn phiên để kết nối" : "Kết nối phiên hiện tại",
                    icon: "bolt.horizontal.fill",
                    style: .primaryBlue,
                    isBusy: connecting,
                    isEnabled: !busy,
                    fullWidth: true
                ) {
                    if slot.selected_session_id.isEmpty {
                        showSessionPicker = true
                    } else {
                        store.dispatchCommand(
                            busyKey: "conn_\(slot.slot_id)",
                            action: "connect_slot",
                            payload: ["slot_id": .string(slot.slot_id)]
                        )
                    }
                }
            }

            // Read-Only Routing / Isolation Policy Badge
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: isAgent6 ? "hexagon.fill" : "sparkles")
                    .font(.system(size: 12))
                    .foregroundStyle(isAgent6 ? BridgeTheme.slotAccent("agent6").fg : BridgeTheme.primaryBlue)
                Text(isAgent6
                     ? "Phiên Hydrogen ngoài quy trình · Chỉ User/Codex gọi · Mặc định chỉ đọc · \(slot.model_label)"
                     : "Tự động chọn Model & Suy luận (CX1–CX4) · \(slot.model_label)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BridgeTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isAgent6 ? BridgeTheme.slotAccent("agent6").bg : BridgeTheme.bgSubtle)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            HStack(spacing: 8) {
                BusyActionButton(
                    title: "+ Tạo phiên sạch mới",
                    style: .outline,
                    isEnabled: !busy,
                    fullWidth: true
                ) {
                    showNewSessionPrompt = true
                }

                BusyActionButton(
                    title: "Chọn phiên khác...",
                    style: .outline,
                    isEnabled: !busy,
                    fullWidth: true
                ) {
                    showSessionPicker = true
                }
            }

            if slot.slot_id == "flexible" {
                BusyActionButton(
                    title: "Xóa ngữ cảnh Slot Linh hoạt (Flex)",
                    style: .outline,
                    isBusy: store.isActionBusy("clear_flex"),
                    isEnabled: !busy,
                    fullWidth: true
                ) {
                    store.dispatchCommand(busyKey: "clear_flex", action: "clear_flexible_context")
                }
            }

            if slot.needs_unknown_ack {
                BusyActionButton(
                    title: "✓ Xác nhận đã đối soát trạng thái Unknown",
                    style: .amber,
                    isBusy: store.isActionBusy("ack_\(slot.slot_id)"),
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "ack_\(slot.slot_id)",
                        action: "acknowledge_unknown",
                        payload: ["slot_id": .string(slot.slot_id)]
                    )
                }
            }

            if slot.needs_ownership_reconcile {
                BusyActionButton(
                    title: "🔓 Đối soát khóa ghi thư mục",
                    busyTitle: "Đang đối soát...",
                    style: .amber,
                    isBusy: store.isActionBusy("rec_own_\(slot.slot_id)"),
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "rec_own_\(slot.slot_id)",
                        action: "reconcile_ownership",
                        payload: ["slot_id": .string(slot.slot_id)]
                    )
                }
            }

            if !slot.error.isEmpty {
                Text("⚠️ \(slot.error)")
                    .font(.system(size: 12))
                    .foregroundStyle(BridgeTheme.dangerRed)
            }
        }
    }

    private var dualQuotaCard: some View {
        let q = store.state.quotas
        let refreshing = q.refreshing || store.isActionBusy("refresh_quotas")

        return BridgeCard {
            HStack {
                Text("Hạn mức Phiên 5h & Tuần")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(BridgeTheme.textPrimary)
                Spacer()
                Button {
                    store.dispatchCommand(busyKey: "refresh_quotas", action: "refresh_quotas")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .bold))
                        Text(refreshing ? "Đang tải..." : "Làm mới")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(BridgeTheme.primaryBlue)
                }
                .buttonStyle(.plain)
                .disabled(refreshing)
            }

            quotaBarRow(
                title: "Codex Pro",
                fiveHourPct: q.codex_5h_pct,
                weeklyPct: q.codex_wk_pct,
                fallbackSummary: q.codex_summary
            )

            quotaBarRow(
                title: "Google AI Ultra",
                fiveHourPct: q.agy_5h_pct,
                weeklyPct: q.agy_wk_pct,
                fallbackSummary: q.agy_summary
            )
        }
    }

    @ViewBuilder
    private func quotaBarRow(title: String, fiveHourPct: Int, weeklyPct: Int, fallbackSummary: String) -> some View {
        let valid5h = (0...100).contains(fiveHourPct)
        let validWk = (0...100).contains(weeklyPct)
        let displayRight = (valid5h || validWk)
            ? "5h: \(valid5h ? "\(fiveHourPct)%" : "—") · Tuần: \(validWk ? "\(weeklyPct)%" : "—")"
            : (fallbackSummary.isEmpty ? "Chưa tải hạn mức" : fallbackSummary)
        let minPct = min(valid5h ? fiveHourPct : 100, validWk ? weeklyPct : 100)
        let barColor = minPct <= 10 ? BridgeTheme.dangerRed : (minPct <= 25 ? BridgeTheme.amber : BridgeTheme.emerald)

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BridgeTheme.textPrimary)
                Spacer()
                Text(displayRight)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(BridgeTheme.textSecondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(BridgeTheme.bgSubtle)
                        .frame(height: 6)
                    Capsule()
                        .fill(barColor)
                        .frame(width: geo.size.width * CGFloat(max(0, min(100, valid5h ? fiveHourPct : 0))) / 100.0, height: 6)
                }
            }
            .frame(height: 6)
        }
    }

    private var approvalSectionCard: some View {
        let wf = store.state.workflows
        let kind = wf.banner_kind
        let needsBlockedResolution = kind == "blocked-step" || kind == "permission-blocked"
        let needsPreWriteGrant = kind == "write-approval"
        let needsResolution = needsBlockedResolution || needsPreWriteGrant

        return BridgeCard {
            Text("Phê duyệt Quyền ghi & Quản trị")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(BridgeTheme.textPrimary)

            if pendingApprovals.isEmpty && !needsResolution {
                Text("Không có yêu cầu cấp quyền nào đang chờ duyệt. Quyền ghi phạm vi hẹp theo kế hoạch DAG sẽ được Bridge cấp tự động.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(BridgeTheme.textSecondary)
            } else {
                if needsPreWriteGrant {
                    BusyActionButton(
                        title: "✓ Cấp quyền ghi cho Tác vụ",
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
                            title: "🤖 Nhờ Codex Duyệt",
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
                            title: "✓ Cấp quyền (1 lần)",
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
                            .foregroundStyle(BridgeTheme.textPrimary)
                        Text(apr.rationale)
                            .font(.system(size: 12))
                            .foregroundStyle(BridgeTheme.textSecondary)
                        let anyAprBusy = store.isActionBusy("apr_\(apr.approval_id)") || store.isActionBusy("rej_\(apr.approval_id)")
                        HStack(spacing: 8) {
                            BusyActionButton(
                                title: "✓ Phê duyệt",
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
                    .background(BridgeTheme.bgShell)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }
}

struct MobileSessionPickerSheet: View {
    @ObservedObject var store: MobileSyncStore
    let slot: MobileSlotDto
    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""
    @State private var tabIndex: Int = 1 // 0: Yêu thích, 1: Tất cả

    private var candidateSessions: [MobileSessionItemDto] {
        let base: [MobileSessionItemDto]
        if tabIndex == 0 {
            base = store.state.discovered_sessions.favorites.filter { $0.provider == slot.provider }
        } else {
            base = slot.provider == "codex"
                ? store.state.discovered_sessions.codex_sessions
                : store.state.discovered_sessions.agy_sessions
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.title.lowercased().contains(q) || $0.session_id.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Picker("Danh mục phiên", selection: $tabIndex) {
                    Text("★ Yêu thích").tag(0)
                    Text("Tất cả phiên (\(slot.provider.uppercased()))").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                .padding(.top, 8)

                List(candidateSessions) { sess in
                    let ownedElsewhere = !sess.assigned_slot.isEmpty && sess.assigned_slot != slot.slot_id
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(sess.title.isEmpty ? sess.session_id : sess.title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(ownedElsewhere ? BridgeTheme.textMuted : BridgeTheme.textPrimary)
                            Text(ownedElsewhere ? "Đang gắn ở \(sess.assigned_slot)" : sess.updated_at)
                                .font(.system(size: 11.5))
                                .foregroundStyle(ownedElsewhere ? BridgeTheme.amber : BridgeTheme.textMuted)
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
                                .foregroundStyle(sess.is_favorite ? BridgeTheme.amber : BridgeTheme.textMuted)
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
                .searchable(text: $searchText, prompt: "Tìm tên hoặc ID phiên...")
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

/// Tab 4: `Thành phẩm` (`.bridge` Artifacts & Live Markdown Reader Sheet — `Bảng 3 - Phải`)
struct ArtifactsView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var selectedCategory: String = "All"
    @State private var searchQuery: String = ""
    @State private var selectedArtifact: MobileArtifactDto?
    @State private var fullMarkdownContent: String = ""
    @State private var loadingDetail: Bool = false
    @State private var showTranslatedVi: Bool = true

    private let categories: [(id: String, label: String)] = [
        ("All", "Tất cả"),
        ("Plan", "Kế hoạch"),
        ("Implementation", "Thực thi"),
        ("Verification", "Kiểm chứng"),
        ("Governance", "Quản trị & VCP")
    ]

    private var filteredArtifacts: [MobileArtifactDto] {
        store.state.artifacts.filter { art in
            let catMatch = (selectedCategory == "All") || (art.category.caseInsensitiveCompare(selectedCategory) == .orderedSame)
            let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let searchMatch = q.isEmpty
                || art.title.lowercased().contains(q)
                || art.location_ref.lowercased().contains(q)
                || art.task_id.lowercased().contains(q)
            return catMatch && searchMatch
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TopSyncHeaderBar(store: store)
            Divider().overlay(BridgeTheme.borderSubtle)

            // `.bridge/` Folder Badge & Category Filter Bar
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "folder")
                        .font(.system(size: 11.5))
                        .foregroundStyle(BridgeTheme.primaryBlue)
                    Text("\(store.state.settings.bridge_docs_folder)/ (\(store.state.settings.gitignore_status_label.isEmpty ? "Đã thêm .gitignore" : store.state.settings.gitignore_status_label))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(BridgeTheme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(BridgeTheme.bgSubtle)
                .clipShape(Capsule())

                Spacer()

                Button {
                    store.dispatchCommand(busyKey: "sync_docs_art", action: "sync_bridge_docs")
                } label: {
                    Label(store.isActionBusy("sync_docs_art") ? "Đang đồng bộ..." : "INDEX.md", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isActionBusy("sync_docs_art"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(BridgeTheme.bgSurface)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(categories, id: \.id) { cat in
                        let active = selectedCategory == cat.id
                        Button {
                            Haptics.tapLight()
                            selectedCategory = cat.id
                        } label: {
                            Text(cat.label)
                                .font(.system(size: 12.5, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? .white : BridgeTheme.textSecondary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(active ? BridgeTheme.primaryBlue : BridgeTheme.bgSubtle)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }
            .background(BridgeTheme.bgSurface)

            Divider().overlay(BridgeTheme.borderSubtle)

            ScrollView {
                LazyVStack(spacing: 10) {
                    if filteredArtifacts.isEmpty {
                        BridgeCard {
                            Text("Chưa có thành phẩm nào trong bộ lọc này")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                            Text("Các tệp kế hoạch (.bridge/plans/...), báo cáo thực thi, kiểm chứng độc lập và VCP Commit sẽ xuất hiện tự động tại đây.")
                                .font(.system(size: 13))
                                .foregroundStyle(BridgeTheme.textSecondary)
                        }
                    } else {
                        ForEach(filteredArtifacts) { art in
                            Button {
                                Haptics.tapLight()
                                openArtifactDetail(art)
                            } label: {
                                BridgeCard(padding: 13) {
                                    HStack(spacing: 10) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 18, weight: .medium))
                                            .foregroundStyle(BridgeTheme.primaryBlue)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(art.title)
                                                .font(.system(size: 13.5, weight: .bold))
                                                .foregroundStyle(BridgeTheme.textPrimary)
                                                .lineLimit(1)
                                            Text("\(art.producer_slot) · \(art.updated_at)")
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(BridgeTheme.textMuted)
                                        }
                                        Spacer()
                                        StatusPill(text: art.validity_status, tone: "green", showDot: false)
                                    }
                                    if !art.location_ref.isEmpty {
                                        Text(art.location_ref)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textMuted)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgShell)
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await store.forceFullRefresh()
            }
        }
        .sheet(item: $selectedArtifact) { art in
            NavigationStack {
                let liveArt = store.state.artifacts.first(where: { $0.artifact_id == art.artifact_id }) ?? art
                let trKey = liveArt.translation_key
                let rawDoc = fullMarkdownContent.isEmpty ? liveArt.summary_md : fullMarkdownContent
                let displayedDoc = (!liveArt.translated_vi.isEmpty && showTranslatedVi)
                    ? liveArt.translated_vi
                    : rawDoc
                let translating = liveArt.is_translating || store.isActionBusy("tr_art_\(liveArt.artifact_id)")
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Button {
                            store.copyToClipboard(displayedDoc)
                        } label: {
                            Label("Chép", systemImage: "doc.on.doc")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            if !liveArt.translated_vi.isEmpty {
                                showTranslatedVi.toggle()
                            } else {
                                showTranslatedVi = true
                                store.dispatchCommand(
                                    busyKey: "tr_art_\(liveArt.artifact_id)",
                                    action: "translate_text",
                                    payload: [
                                        "source_key": .string(trKey),
                                        "text": .string(rawDoc)
                                    ]
                                )
                            }
                        } label: {
                            Label(translating ? "Đang dịch..." : (!liveArt.translated_vi.isEmpty && showTranslatedVi ? "Bản gốc" : "Dịch TV"), systemImage: "globe")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(translating || rawDoc.isEmpty)

                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(BridgeTheme.bgSurface)

                    if !liveArt.translation_error.isEmpty && liveArt.translated_vi.isEmpty && !translating {
                        Text("⚠️ Lỗi dịch TV: \(liveArt.translation_error)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(BridgeTheme.dangerRed)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(BridgeTheme.dangerSoft)
                    }

                    Divider()

                    ScrollView {
                        if loadingDetail && fullMarkdownContent.isEmpty {
                            ProgressView("Đang tải nội dung từ kho .bridge/ trên PC...")
                                .padding(24)
                        } else if displayedDoc.isEmpty {
                            Text("(Tệp không có nội dung)")
                                .font(.system(size: 13))
                                .foregroundStyle(BridgeTheme.textMuted)
                                .padding(14)
                        } else {
                            Style3BFormattedDocumentView(
                                store: store,
                                documentId: "art_detail_\(liveArt.artifact_id)_\(showTranslatedVi ? "vi" : "raw")",
                                rawText: displayedDoc,
                                allowFilePreviewSheet: true
                            )
                            .padding(14)
                        }
                    }
                    .background(BridgeTheme.bgShell)
                }
                .navigationTitle("Chi tiết: \(liveArt.title)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Đóng") { selectedArtifact = nil }
                    }
                }
            }
            .presentationDetents([.fraction(0.75), .large])
        }
    }

    private func openArtifactDetail(_ art: MobileArtifactDto) {
        selectedArtifact = art
        fullMarkdownContent = art.summary_md
        showTranslatedVi = true
        loadingDetail = true
        store.dispatchCommand(
            busyKey: "read_art_\(art.artifact_id)",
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
