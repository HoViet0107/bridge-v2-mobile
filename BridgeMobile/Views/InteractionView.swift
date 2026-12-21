import SwiftUI

// MARK: - Top Sync Header Wrapper (Shared Across Root Tabs)

struct TopSyncHeaderBar: View {
    @ObservedObject var store: MobileSyncStore
    var onOpenProjectSheet: (() -> Void)? = nil
    var onOpenNotificationCenter: (() -> Void)? = nil

    var body: some View {
        AppRootHeaderBar(
            store: store,
            onOpenProjectSheet: onOpenProjectSheet,
            onOpenNotificationCenter: onOpenNotificationCenter
        )
    }
}

// MARK: - Phase 1: Interaction Hub (01A -> 01B / 02A / 02B / 03A / 03B / 04A)

private struct PlanReviewContext: Identifiable {
    let plan: MobilePlanCardDto
    let sourceMessage: MobileChatMessageDto
    var id: String { "\(plan.plan_uid)::\(sourceMessage.message_uid)" }
}

struct InteractionView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var searchQuery: String = ""
    @State private var navPath: [String] = []

    private var activeWorkflowSummary: MobileTaskSummaryDto? {
        let activeId = store.state.workflows.active_task_id
        if let found = store.state.workflows.tasks.first(where: { $0.task_id == activeId }) {
            return found
        }
        return store.state.workflows.tasks.first
    }

    private var pendingPlanCount: Int {
        var seen = Set<String>()
        var count = 0
        for msg in store.state.group_messages {
            if let p = msg.plan_card, p.linked_task_id.isEmpty, seen.insert(p.plan_uid).inserted {
                count += 1
            }
        }
        if let codex = store.state.slots.first(where: { $0.slot_id == "codex" }) {
            for msg in codex.messages {
                if let p = msg.plan_card, p.linked_task_id.isEmpty, seen.insert(p.plan_uid).inserted {
                    count += 1
                }
            }
        }
        return count
    }

    private var orderedChannels: [String] {
        var base = ["codex", "hydrogen", "neon", "carbon", "flexible"]
        for orchId in ["neon_orchestrator", "carbon_orchestrator"] {
            if let s = slotFor(orchId), !s.messages.isEmpty {
                base.append(orchId)
            }
        }
        base.append("agent6")
        return base
    }

    private func slotFor(_ id: String) -> MobileSlotDto? {
        store.state.slots.first { $0.slot_id.lowercased() == id.lowercased() }
    }

    private func filteredSlots() -> [String] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return orderedChannels }
        return orderedChannels.filter { sid in
            let meta = BridgeTheme.slotIdentity(sid, displayName: slotFor(sid)?.display_name, roleLabel: slotFor(sid)?.role_label)
            if meta.shortName.lowercased().contains(q) || meta.roleLabel.lowercased().contains(q) || "slot \(meta.slotNumber)".contains(q) {
                return true
            }
            if let slot = slotFor(sid) {
                if slot.current_assignment.lowercased().contains(q) { return true }
                if slot.messages.contains(where: { $0.body.lowercased().contains(q) || $0.author.lowercased().contains(q) }) {
                    return true
                }
            }
            return false
        }
    }

    private var matchesGroupSearch: Bool {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return true }
        if "kênh chung".contains(q) || "group".contains(q) || "nhóm phối hợp".contains(q) { return true }
        return store.state.group_messages.contains { $0.body.lowercased().contains(q) || $0.author.lowercased().contains(q) }
    }

    private func openChannel(_ channelId: String) {
        BridgeTheme.tapLight()
        store.selectedChannel = channelId
        if navPath != [channelId] {
            navPath = [channelId]
        }
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            VStack(spacing: 0) {
                TopSyncHeaderBar(store: store)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Title Bar (01A)
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tương tác")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                Text("Trao đổi nhóm và từng Agent theo vai trò")
                                    .font(.system(size: 13))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            }
                            Spacer()
                            if pendingPlanCount > 0 {
                                StatusPill(text: "\(pendingPlanCount) kế hoạch chờ duyệt", tone: "amber", showDot: true)
                            }
                        }

                        BridgeSearchField(placeholder: "Tìm kênh, agent hoặc nội dung tin nhắn...", text: $searchQuery)

                        // Unpaired Notice Banner
                        if store.endpoint == nil {
                            BridgeCard(background: BridgeTheme.amberSoft, border: BridgeTheme.amberBorder) {
                                HStack(spacing: 12) {
                                    Image(systemName: "qrcode.viewfinder")
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundColor(BridgeTheme.amber)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Chưa ghép nối với Bridge PC")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                        Text("Quét mã QR trên Bridge V2 Windows để đồng bộ hội thoại và phê duyệt từ xa.")
                                            .font(.system(size: 12))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                    }
                                    Spacer(minLength: 4)
                                    Button {
                                        store.showPairingSheet = true
                                    } label: {
                                        Text("Ghép nối")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .frame(minHeight: 36)
                                            .background(Capsule().fill(BridgeTheme.primaryBlue))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Active Workflow Context Strip (Quick Jump)
                        if let wf = activeWorkflowSummary {
                            Button {
                                BridgeTheme.tapLight()
                                store.navigateToWorkflowStep(wf.task_id)
                            } label: {
                                let allDone = wf.total_steps <= 1 || wf.completed_steps >= wf.total_steps
                                let wp = wf.state_tone.isEmpty
                                    ? BridgeTheme.workStatusPalette(state: wf.state, userAccepted: wf.user_accepted && allDone)
                                    : BridgeTheme.toneColors(wf.state_tone)
                                HStack(spacing: 10) {
                                    Image(systemName: "arrow.triangle.branch")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(wp.fg)
                                        .frame(width: 32, height: 32)
                                        .background(Circle().fill(wp.bg))

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(wf.created_at_label.isEmpty ? wf.task_id : wf.created_at_label)
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundColor(BridgeTheme.textPrimary)
                                            Text(wf.state_label.isEmpty ? "Đang theo dõi" : wf.state_label)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(wp.fg)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(wp.bg))
                                        }
                                        Text(wf.title.isEmpty ? wf.objective : wf.title)
                                            .font(.system(size: 12))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 4)

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("\(wf.completed_steps)/\(max(wf.total_steps, 1)) bước")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                        Text("Mở Quy trình ›")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                    }
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(BridgeTheme.bgSurface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        // Group Coordination Section (01A)
                        if matchesGroupSearch {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Nhóm phối hợp")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                    .padding(.horizontal, 2)

                                ConversationHubRowCard(
                                    channelId: "group",
                                    title: "Kênh Chung",
                                    subtitle: "Nhóm phối hợp 8 Agent · Điều phối chung",
                                    lastMessage: store.state.group_messages.last,
                                    badgeText: pendingPlanCount > 0 ? "Có kế hoạch mới" : nil,
                                    badgeTone: "amber",
                                    isBusy: store.state.slots.contains(where: { $0.is_busy }),
                                    isConnected: store.endpoint != nil,
                                    hasDraft: !store.draft(for: "group").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                    isWorkflowOnly: false
                                ) {
                                    openChannel("group")
                                }
                            }
                        }

                        // Per-Agent Channels Section (01A — 5 main slots + Agent 6 read-only)
                        let slotsToDisplay = filteredSlots()
                        if !slotsToDisplay.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Kênh riêng từng Agent")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                    .padding(.horizontal, 2)

                                VStack(spacing: 8) {
                                    ForEach(slotsToDisplay, id: \.self) { sid in
                                        let slot = slotFor(sid)
                                        let meta = BridgeTheme.slotIdentity(
                                            sid,
                                            displayName: slot?.display_name,
                                            roleLabel: slot?.role_label
                                        )
                                        let approvalCount = slot?.pending_approval_count ?? 0
                                        let codexPlans = (sid == "codex") ? pendingPlanCount : 0
                                        let badge: String? = {
                                            if codexPlans > 0 { return "\(codexPlans) kế hoạch chờ duyệt" }
                                            if approvalCount > 0 { return "Chờ duyệt: \(approvalCount)" }
                                            if sid == "neon_orchestrator" || sid == "carbon_orchestrator" { return "Orchestrator · Chỉ đọc" }
                                            if meta.isWorkflowOnly { return "Chỉ đọc · Ngoài luồng" }
                                            return "Lịch sử chỉ đọc"
                                        }()
                                        let tone = (codexPlans > 0 || approvalCount > 0) ? "amber" : "gray"

                                        ConversationHubRowCard(
                                            channelId: sid,
                                            title: "\(meta.shortName) · Slot \(meta.slotNumber)",
                                            subtitle: (slot?.current_assignment.isEmpty == false)
                                                ? (slot?.current_assignment ?? meta.roleLabel)
                                                : meta.roleLabel,
                                            lastMessage: slot?.messages.last,
                                            badgeText: badge,
                                            badgeTone: tone,
                                            isBusy: slot?.is_busy ?? false,
                                            isConnected: slot?.is_connected ?? false,
                                            hasDraft: !store.draft(for: sid).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                            isWorkflowOnly: meta.isWorkflowOnly
                                        ) {
                                            openChannel(sid)
                                        }
                                    }
                                }
                            }
                        } else if !matchesGroupSearch {
                            BridgeEmptyStateCard(
                                icon: "magnifyingglass",
                                title: "Không tìm thấy hội thoại khớp",
                                message: "Thử tìm với tên Agent (Codex, Neon, Carbon, Hydrogen), Kênh Chung hoặc từ khóa ngắn hơn.",
                                actionLabel: "Xóa bộ lọc"
                            ) {
                                searchQuery = ""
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
            .navigationDestination(for: String.self) { channelId in
                InteractionThreadDetailView(
                    store: store,
                    channelId: channelId,
                    onGoToGeneral: {
                        store.selectedChannel = "group"
                        navPath = ["group"]
                    }
                )
            }
        }
        .onChange(of: store.pendingFocusPlanSeq) { _ in
            if !store.pendingFocusPlanUid.isEmpty {
                let target = store.selectedChannel.isEmpty ? "codex" : store.selectedChannel
                navPath = [target]
            }
        }
        .onAppear {
            if !store.pendingFocusPlanUid.isEmpty && navPath.isEmpty {
                let target = store.selectedChannel.isEmpty ? "codex" : store.selectedChannel
                navPath = [target]
            }
        }
    }
}

// MARK: - 01A Row Card

private struct ConversationHubRowCard: View {
    let channelId: String
    let title: String
    let subtitle: String
    let lastMessage: MobileChatMessageDto?
    let badgeText: String?
    let badgeTone: String
    let isBusy: Bool
    let isConnected: Bool
    let hasDraft: Bool
    let isWorkflowOnly: Bool
    let onTap: () -> Void

    var body: some View {
        let isGroup = (channelId == "group")
        let meta = BridgeTheme.slotIdentity(channelId)
        let iconName = isGroup ? "bubble.left.and.bubble.right.fill" : meta.symbol
        let fgColor = isGroup ? BridgeTheme.primaryBlue : meta.fg
        let bgColor = isGroup ? BridgeTheme.primaryBlueSoft : meta.bg

        Button(action: onTap) {
            HStack(alignment: .top, spacing: 12) {
                ZStack(alignment: .bottomTrailing) {
                    Circle()
                        .fill(bgColor)
                        .frame(width: 46, height: 46)
                        .overlay(
                            Image(systemName: iconName)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(fgColor)
                        )

                    if isConnected || isBusy {
                        Circle()
                            .fill(isBusy ? BridgeTheme.amber : BridgeTheme.emerald)
                            .frame(width: 11, height: 11)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(BridgeTheme.textPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if let msg = lastMessage, !msg.sent_time_label.isEmpty {
                            Text(msg.sent_time_label)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(BridgeTheme.textMuted)
                        }
                    }

                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isWorkflowOnly ? BridgeTheme.textMuted : BridgeTheme.textSecondary)
                        .lineLimit(1)

                    if let msg = lastMessage {
                        let previewSource = !msg.report_summary_headline.isEmpty
                            ? msg.report_summary_headline
                            : msg.body.replacingOccurrences(of: "\n", with: " ")
                        Text("\(msg.author): \(previewSource)")
                            .font(.system(size: 13))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .lineLimit(2)
                    } else {
                        Text(isWorkflowOnly
                             ? "Slot phản biện chỉ hoạt động tự động trong Quy trình."
                             : "Chưa có tin nhắn nào trong phiên hiện tại.")
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textMuted)
                            .lineLimit(1)
                    }

                    HStack(spacing: 6) {
                        if isBusy {
                            StatusPill(text: "Đang xử lý...", tone: "blue", showDot: true)
                        }
                        if let badgeText {
                            StatusPill(text: badgeText, tone: badgeTone, showDot: badgeTone == "amber")
                        }
                        if hasDraft {
                            StatusPill(text: "Bản nháp", tone: "amber", showDot: false)
                        }
                    }
                    .padding(.top, 2)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(BridgeTheme.textMuted)
                    .padding(.top, 14)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(BridgeTheme.bgSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 01B / 02A / 03A / 03B Chat Detail View (Hides TabBar)

struct InteractionThreadDetailView: View {
    @ObservedObject var store: MobileSyncStore
    let channelId: String
    var onGoToGeneral: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var isPinnedToBottom: Bool = true
    @State private var hasUnreadWhileScrolledUp: Bool = false
    @State private var scrollToBottomTrigger: Int = 0
    @State private var activePlanReview: PlanReviewContext? = nil
    @FocusState private var composerFocused: Bool

    private var isGroup: Bool { channelId == "group" }
    private var isCodex: Bool { channelId == "codex" }

    private var currentSlot: MobileSlotDto? {
        if isGroup {
            return store.state.slots.first(where: { $0.slot_id == "codex" })
        }
        return store.state.slots.first(where: { $0.slot_id.lowercased() == channelId.lowercased() })
    }

    private var identity: BridgeTheme.SlotIdentity {
        BridgeTheme.slotIdentity(
            channelId,
            displayName: currentSlot?.display_name,
            roleLabel: currentSlot?.role_label
        )
    }

    private var activeMessages: [MobileChatMessageDto] {
        if isGroup {
            return store.state.group_messages
        }
        return currentSlot?.messages ?? []
    }

    private var activeWorkflowSummary: MobileTaskSummaryDto? {
        let activeId = store.state.workflows.active_task_id
        return store.state.workflows.tasks.first(where: { $0.task_id == activeId })
            ?? store.state.workflows.tasks.first
    }

    private var firstUnlinkedPlanInThread: PlanReviewContext? {
        for msg in activeMessages.reversed() {
            if let p = msg.plan_card, p.linked_task_id.isEmpty {
                return PlanReviewContext(plan: p, sourceMessage: msg)
            }
        }
        return nil
    }

    private var isSendingSlotBusy: Bool {
        if isGroup {
            return store.state.slots.contains(where: { $0.is_busy || $0.is_cancelling })
        }
        return (currentSlot?.is_busy ?? false) || (currentSlot?.is_cancelling ?? false)
    }

    private func focusPlanIfPresent(proxy: ScrollViewProxy) {
        let focusUid = store.pendingFocusPlanUid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !focusUid.isEmpty else { return }
        if let targetMsg = activeMessages.first(where: { $0.plan_card?.plan_uid == focusUid }) {
            isPinnedToBottom = false
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo("plan:\(focusUid)", anchor: .center)
            }
            if let plan = targetMsg.plan_card {
                activePlanReview = PlanReviewContext(plan: plan, sourceMessage: targetMsg)
            }
            store.pendingFocusPlanUid = ""
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Custom Navigation Sub-Header (Light Theme, >= 44pt back target)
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
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isGroup {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Kênh Chung")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        Text("Nhóm phối hợp 8 Agent")
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textSecondary)
                    }
                } else {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(identity.bg)
                            .frame(width: 32, height: 32)
                            .overlay(
                                Image(systemName: identity.symbol)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(identity.fg)
                            )
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(identity.shortName) · Slot \(identity.slotNumber)")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                            Text(identity.roleLabel)
                                .font(.system(size: 11))
                                .foregroundColor(BridgeTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                if let wf = activeWorkflowSummary {
                    Button {
                        BridgeTheme.tapLight()
                        store.navigateToWorkflowStep(wf.task_id)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 11, weight: .semibold))
                            Text(wf.task_id)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                        }
                        .foregroundColor(BridgeTheme.primaryBlue)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(BridgeTheme.primaryBlueSoft))
                        .overlay(Capsule().stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(BridgeTheme.bgSurface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(BridgeTheme.borderSubtle).frame(height: 1)
            }

            // Read-only Orchestrator context banner with bidirectional link back to Flowcard!
            if channelId == "neon_orchestrator" || channelId == "carbon_orchestrator" {
                let linkedSlot = store.state.slots.first(where: { $0.slot_id.lowercased() == channelId.lowercased() })
                let linkedWf = linkedSlot?.active_recovery_workflow_id ?? ""
                let linkedRec = linkedSlot?.active_recovery_session_id ?? ""
                HStack(spacing: 8) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Kênh thực thi Orchestrator (Chỉ đọc)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255))
                        Text(linkedWf.isEmpty ? "Nhận nhiệm vụ tự động từ Flowcard." : "Phiên \(linkedRec) · \(linkedWf)")
                            .font(.system(size: 10.5))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if !linkedWf.isEmpty {
                        Button("Quay lại Flowcard") {
                            store.navigateToWorkflowStep(linkedWf)
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255)))
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(red: 240 / 255, green: 253 / 255, blue: 250 / 255))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color(red: 153 / 255, green: 246 / 255, blue: 228 / 255)).frame(height: 1)
                }
            }

            // Optional Pending Plan Quick Banner inside Codex / Kênh Chung
            if (isGroup || isCodex), let pendingCtx = firstUnlinkedPlanInThread {
                Button {
                    BridgeTheme.tapLight()
                    activePlanReview = pendingCtx
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(BridgeTheme.amber)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Kế hoạch chờ phê duyệt: \(pendingCtx.plan.title)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .lineLimit(1)
                            Text("Chạm để xem bước, phạm vi tệp và quyết định duyệt (04A)")
                                .font(.system(size: 11))
                                .foregroundColor(BridgeTheme.textSecondary)
                        }
                        Spacer()
                        Text("Xem ›")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(BridgeTheme.amberSoft)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(BridgeTheme.amberBorder).frame(height: 1)
                    }
                }
                .buttonStyle(.plain)
            }

            // Message Stream (60fps Coalesced & Scroll-Position Safe)
            ScrollViewReader { proxy in
                ZStack(alignment: .bottomTrailing) {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if store.endpoint == nil {
                                BridgeEmptyStateCard(
                                    icon: "qrcode.viewfinder",
                                    title: "Chưa kết nối với Bridge PC",
                                    message: "Quét QR trên PC để tải lịch sử và trò chuyện trực tiếp.",
                                    actionLabel: "Mở màn hình ghép nối"
                                ) {
                                    store.showPairingSheet = true
                                }
                            } else if activeMessages.isEmpty {
                                BridgeEmptyStateCard(
                                    icon: isGroup ? "bubble.left.and.bubble.right" : identity.symbol,
                                    title: isGroup ? "Kênh Chung chưa có tin nhắn" : "\(identity.shortName) đang chờ lệnh",
                                    message: isGroup
                                        ? "Gửi yêu cầu ở khung dưới tới Codex với 5 chế độ rõ ràng: Trao đổi, Khảo sát, Kiểm tra chất lượng, Lập kế hoạch hoặc Điều chỉnh kế hoạch."
                                        : "Kênh lịch sử chỉ đọc. Gửi yêu cầu mới tại Kênh chung — Codex."
                                )
                            } else {
                                if !isGroup,
                                   let slot = currentSlot,
                                   !slot.selected_session_id.isEmpty,
                                   (slot.history_has_more || activeMessages.count >= 40) {
                                    Button {
                                        isPinnedToBottom = false
                                        store.dispatchCommand(
                                            busyKey: "older_\(slot.slot_id)",
                                            action: "load_older_history",
                                            payload: ["slot_id": .string(slot.slot_id)]
                                        )
                                    } label: {
                                        HStack(spacing: 6) {
                                            if store.isActionBusy("older_\(slot.slot_id)") || slot.history_loading {
                                                ProgressView().scaleEffect(0.8)
                                            } else {
                                                Image(systemName: "arrow.up.circle")
                                            }
                                            Text(store.isActionBusy("older_\(slot.slot_id)") ? "Đang tải tin cũ..." : "Tải thêm tin nhắn cũ hơn")
                                        }
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .frame(minHeight: 38)
                                        .background(Capsule().fill(BridgeTheme.bgSurface))
                                        .overlay(Capsule().stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                                    }
                                    .disabled(store.isActionBusy("older_\(slot.slot_id)"))
                                    .buttonStyle(.plain)
                                }

                                ForEach(activeMessages) { msg in
                                    ChatMessageRow(
                                        store: store,
                                        msg: msg,
                                        isGroupChannel: isGroup,
                                        onOpenPlanReview: { plan, sourceMsg in
                                            activePlanReview = PlanReviewContext(plan: plan, sourceMessage: sourceMsg)
                                        }
                                    )
                                    .id(msg.message_uid)
                                }
                            }

                            Color.clear
                                .frame(height: 6)
                                .id("BOTTOM_ANCHOR")
                                .onAppear {
                                    isPinnedToBottom = true
                                    hasUnreadWhileScrolledUp = false
                                }
                                .onDisappear {
                                    isPinnedToBottom = false
                                }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                    }
                    .background(BridgeTheme.bgCanvas)
                    .scrollDismissesKeyboard(.interactively)
                    .refreshable {
                        await store.forceFullRefresh()
                    }
                    .onChange(of: activeMessages.last?.message_uid ?? "") { _ in
                        if isPinnedToBottom {
                            withAnimation(.easeOut(duration: 0.18)) {
                                proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                            }
                        } else {
                            hasUnreadWhileScrolledUp = true
                        }
                    }
                    .onChange(of: activeMessages.last?.body.count ?? 0) { _ in
                        if isPinnedToBottom && (activeMessages.last?.streaming == true) {
                            proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                        }
                    }
                    .onChange(of: scrollToBottomTrigger) { _ in
                        isPinnedToBottom = true
                        hasUnreadWhileScrolledUp = false
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                        }
                    }
                    .onChange(of: store.pendingFocusPlanSeq) { _ in
                        focusPlanIfPresent(proxy: proxy)
                    }
                    .onChange(of: store.pendingPlanFocusSyncCompletedSeq) { _ in
                        focusPlanIfPresent(proxy: proxy)
                    }
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            if !store.pendingFocusPlanUid.isEmpty {
                                focusPlanIfPresent(proxy: proxy)
                            } else if !activeMessages.isEmpty {
                                proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
                            }
                        }
                    }

                    // Jump-to-latest Pill when user scrolled upward
                    if !isPinnedToBottom && !activeMessages.isEmpty {
                        Button {
                            BridgeTheme.tapLight()
                            scrollToBottomTrigger += 1
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 12, weight: .bold))
                                Text(hasUnreadWhileScrolledUp ? "Tin nhắn mới" : "Xuống tin mới")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(minHeight: 38)
                            .background(Capsule().fill(BridgeTheme.primaryBlue))
                            .shadow(color: Color.black.opacity(0.14), radius: 6, y: 2)
                        }
                        .padding(14)
                        .buttonStyle(.plain)
                    }
                }
            }

            // Bottom Composer (or Read-Only Notice for Agent 6)
            composerArea
        }
        .background(BridgeTheme.bgCanvas)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $activePlanReview) { ctx in
            PlanReviewDetailSheet(store: store, plan: ctx.plan, sourceMessage: ctx.sourceMessage)
        }
        .onAppear {
            store.selectedChannel = channelId
        }
    }

    @ViewBuilder
    private var composerArea: some View {
        // V3.1 Decision 2.1 / Section 11 (P1-1): ONLY `Kênh chung — Codex` (`group`) allows input;
        // every individual agent channel (`01 Codex` .. `08 Carbon Orchestrator`) is strictly read-only history.
        if !isGroup {
            HStack(spacing: 10) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(BridgeTheme.textSecondary)
                Text("Kênh lịch sử chỉ đọc. Gửi yêu cầu mới tại Kênh chung — Codex.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BridgeTheme.textSecondary)
                Spacer()
                Button("Kênh chung") {
                    BridgeTheme.tapLight()
                    if let onGoToGeneral = onGoToGeneral {
                        onGoToGeneral()
                    } else {
                        store.selectedChannel = "group"
                        dismiss()
                    }
                }
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(BridgeTheme.primaryBlue)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(BridgeTheme.bgSurface)
            .overlay(alignment: .top) {
                Rectangle().fill(BridgeTheme.borderSubtle).frame(height: 1)
            }
        } else {
            let targetSlotId = isGroup ? "codex" : channelId
            let targetSend = isGroup ? "group" : channelId
            let draftBinding = Binding<String>(
                get: { store.draft(for: channelId) },
                set: { store.setDraft($0, for: channelId) }
            )
            let trimmed = draftBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)

            VStack(spacing: 8) {
                // Clean 3-mode selector in Kênh chung (Điều chỉnh kế hoạch & Kiểm tra chất lượng live inside Workflows!)
                if isGroup || isCodex {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach([
                                ("exchange", "Trao đổi"),
                                ("survey", "Khảo sát"),
                                ("plan", "Lập kế hoạch")
                            ], id: \.0) { modeId, modeTitle in
                                Button {
                                    BridgeTheme.tapLight()
                                    store.chatMode = modeId
                                    store.askCodexForPlan = (modeId == "plan")
                                    if modeId == "survey" {
                                        store.surveyTarget = "auto"
                                        store.dispatchCommand(
                                            busyKey: "survey_target",
                                            action: "v31_set_survey_target",
                                            payload: ["survey_target": .string("auto")]
                                        )
                                    }
                                } label: {
                                    Text(modeTitle)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(store.chatMode == modeId ? .white : BridgeTheme.textPrimary)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule().fill(store.chatMode == modeId ? BridgeTheme.primaryBlue : BridgeTheme.bgSubtle)
                                        )
                                        .overlay(
                                            Capsule().stroke(store.chatMode == modeId ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    // Section 11: Survey target picker (auto | hydrogen | helium) when Khảo sát mode is active
                    if store.chatMode == "survey" {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                Text("Khảo sát bằng:")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                ForEach([
                                    ("auto", "Tự động"),
                                    ("hydrogen", "02 · Hydrogen"),
                                    ("helium", "06 · Helium")
                                ], id: \.0) { tId, tTitle in
                                    let isSelected = store.surveyTarget == tId
                                    let isOnline: Bool = {
                                        if tId == "hydrogen" {
                                            return store.state.slots.first(where: { $0.slot_id == "hydrogen" })?.is_connected ?? false
                                        } else if tId == "helium" {
                                            return store.state.slots.first(where: { $0.slot_id == "agent6" })?.is_connected ?? false
                                        } else {
                                            return store.state.slots.contains(where: { ($0.slot_id == "hydrogen" || $0.slot_id == "agent6") && $0.is_connected })
                                        }
                                    }()
                                    Button {
                                        BridgeTheme.tapLight()
                                        store.surveyTarget = tId
                                        store.dispatchCommand(
                                            busyKey: "survey_target",
                                            action: "v31_set_survey_target",
                                            payload: ["survey_target": .string(tId)]
                                        )
                                    } label: {
                                        HStack(spacing: 4) {
                                            Circle()
                                                .fill(isOnline ? BridgeTheme.emerald : BridgeTheme.textMuted)
                                                .frame(width: 6, height: 6)
                                            Text(tTitle)
                                                .font(.system(size: 11, weight: .bold))
                                        }
                                        .foregroundColor(isSelected ? Color(red: 14 / 255, green: 116 / 255, blue: 144 / 255) : BridgeTheme.textPrimary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            Capsule().fill(isSelected ? Color(red: 236 / 255, green: 254 / 255, blue: 255 / 255) : BridgeTheme.bgSubtle)
                                        )
                                        .overlay(
                                            Capsule().stroke(isSelected ? Color(red: 8 / 255, green: 145 / 255, blue: 178 / 255) : BridgeTheme.borderSubtle, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                }

                if (isGroup || isCodex) && !store.state.v31_mode_suggestion.isEmpty && ["survey", "plan"].contains(store.state.v31_mode_suggestion) {
                    let sug = store.state.v31_mode_suggestion
                    let sugLabel: String = {
                        switch sug {
                        case "survey": return "Khảo sát"
                        case "plan": return "Lập kế hoạch"
                        default: return "Trao đổi"
                        }
                    }()
                    HStack(spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.primaryBlue)
                        Text("Gợi ý chế độ: \(sugLabel) (không tự chuyển)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(BridgeTheme.primaryBlue)
                            .lineLimit(1)
                        Spacer()
                        Button("Chuyển") {
                            BridgeTheme.tapLight()
                            store.chatMode = sug
                            store.askCodexForPlan = (sug == "plan")
                            if sug == "survey" {
                                store.surveyTarget = "auto"
                                store.dispatchCommand(
                                    busyKey: "survey_target",
                                    action: "v31_set_survey_target",
                                    payload: ["survey_target": .string("auto")]
                                )
                            }
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(BridgeTheme.primaryBlue))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.primaryBlueSoft))
                    .padding(.horizontal, 14)
                }

                HStack(alignment: .bottom, spacing: 8) {
                    TextField(
                        store.chatMode == "plan"
                            ? "Mô tả yêu cầu để Codex lập kế hoạch..."
                            : (store.chatMode == "adjust_plan"
                                ? "Mô tả điều chỉnh kế hoạch..."
                                : (store.chatMode == "quality_check"
                                    ? "Mô tả phạm vi cần kiểm tra chất lượng / bảo mật (chỉ đọc)..."
                                    : (store.chatMode == "survey" ? "Nhập nội dung để Hydrogen / Helium khảo sát chỉ đọc..." : "Trao đổi với Codex..."))),
                        text: draftBinding,
                        axis: .vertical
                    )
                    .lineLimit(1...5)
                    .font(.system(size: 14))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(BridgeTheme.bgSubtle)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(composerFocused ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: 1)
                    )
                    .focused($composerFocused)

                    if isSendingSlotBusy {
                        let activeBusySlotId = store.state.slots.first(where: { $0.is_busy || $0.is_cancelling })?.slot_id ?? targetSlotId
                        Button {
                            BridgeTheme.notifyWarning()
                            store.cancelLocalAndRemote(
                                busyKey: "send_msg_\(activeBusySlotId)",
                                remoteCancelAction: "cancel_slot_turn",
                                payload: ["slot_id": .string(activeBusySlotId)]
                            )
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(BridgeTheme.dangerRed))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dừng lượt đang chạy")
                    } else {
                        Button {
                            guard !trimmed.isEmpty, store.endpoint != nil else { return }
                            let textToSend = draftBinding.wrappedValue
                            BridgeTheme.tapLight()
                            store.setDraft("", for: channelId)
                            isPinnedToBottom = true
                            composerFocused = false
                            store.dispatchCommand(
                                busyKey: "send_msg_\(targetSlotId)",
                                action: "send_message",
                                payload: [
                                    "target": .string(targetSend),
                                    "text": .string(textToSend),
                                    "ask_plan": .bool((isGroup || isCodex) && store.chatMode == "plan"),
                                    "chat_mode": .string(store.chatMode),
                                    "survey_target": .string(store.surveyTarget)
                                ]
                            ) { _ in
                                // Keep UI clear on error feedback; user can retype or resend
                            }
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                                .background(
                                    Circle().fill(
                                        trimmed.isEmpty || store.endpoint == nil
                                            ? BridgeTheme.textMuted
                                            : BridgeTheme.primaryBlue
                                    )
                                )
                        }
                        .disabled(trimmed.isEmpty || store.endpoint == nil)
                        .buttonStyle(.plain)
                        .accessibilityLabel("Gửi tin nhắn")
                    }
                }
                .padding(.horizontal, 14)
            }
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(BridgeTheme.bgSurface)
            .overlay(alignment: .top) {
                Rectangle().fill(BridgeTheme.borderSubtle).frame(height: 1)
            }
        }
    }
}

private struct ToggleModePill: View {
    let icon: String
    let title: String
    @Binding var isOn: Bool
    let activeColor: Color

    var body: some View {
        Button {
            BridgeTheme.tapLight()
            isOn.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundColor(isOn ? activeColor : BridgeTheme.textSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .frame(minHeight: 34)
            .background(Capsule().fill(isOn ? activeColor.opacity(0.12) : BridgeTheme.bgSubtle))
            .overlay(Capsule().stroke(isOn ? activeColor.opacity(0.55) : BridgeTheme.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Chat Message Row (3-Part Agent Identity, Flowcard Link, Report Summary, Style 3B)

struct ChatMessageRow: View {
    @ObservedObject var store: MobileSyncStore
    let msg: MobileChatMessageDto
    var isGroupChannel: Bool = false
    var onOpenPlanReview: ((MobilePlanCardDto, MobileChatMessageDto) -> Void)? = nil

    @State private var showFullReport: Bool = false
    @State private var showTranslated: Bool = false

    private var isUser: Bool { msg.sender_kind.lowercased() == "you" }
    private var isError: Bool { msg.sender_kind.lowercased() == "error" }

    private var displayedBody: String {
        if showTranslated && !msg.translated_vi.isEmpty {
            return msg.translated_vi
        }
        return msg.body
    }

    private var timestampLabel: String {
        let trimmed = msg.sent_time_label.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Không rõ giờ" : trimmed
    }

    var body: some View {
        if isUser {
            userMessageBubble
        } else {
            agentOrBridgeCard
        }
    }

    private var userMessageBubble: some View {
        HStack {
            Spacer(minLength: 48)
            VStack(alignment: .trailing, spacing: 4) {
                Text(msg.body)
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(BridgeTheme.primaryBlue)
                    )

                Text("Bạn · \(timestampLabel)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(BridgeTheme.textMuted)
            }
        }
    }

    private var agentOrBridgeCard: some View {
        let identity = BridgeTheme.slotIdentity(msg.slot_id, displayName: msg.author)
        let accentBar = isError ? BridgeTheme.dangerRed : identity.fg
        let cardBg = isError ? BridgeTheme.dangerSoft : BridgeTheme.bgSurface
        let cardBorder = isError ? BridgeTheme.dangerBorder : BridgeTheme.borderSubtle

        return HStack(alignment: .top, spacing: 0) {
            // 3px Vertical Left Accent Bar (Agent Identity)
            Rectangle()
                .fill(accentBar)
                .frame(width: 3.5)

            VStack(alignment: .leading, spacing: 8) {
                // 3-Part Identity Header: Avatar + [Tên · Slot XX · Vai trò] + Real Timestamp
                HStack(alignment: .center, spacing: 8) {
                    Circle()
                        .fill(isError ? BridgeTheme.dangerSoft : identity.bg)
                        .frame(width: 28, height: 28)
                        .overlay(
                            Image(systemName: isError ? "exclamationmark.triangle.fill" : identity.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(accentBar)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(identity.shortName)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .layoutPriority(1)
                            Text("· Slot \(identity.slotNumber)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(accentBar)
                                .layoutPriority(1)
                            if isGroupChannel {
                                Text("· \(identity.roleLabel)")
                                    .font(.system(size: 11))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                        HStack(spacing: 6) {
                            Text(timestampLabel)
                                .font(.system(size: 11))
                                .foregroundColor(BridgeTheme.textMuted)
                                .layoutPriority(1)
                            if !msg.model_badge.isEmpty {
                                Text("· \(msg.model_badge)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(BridgeTheme.textMuted)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if msg.streaming {
                        StatusPill(text: "Đang trả lời", tone: "blue", showDot: true)
                    } else if !msg.status_text.isEmpty {
                        let tone = msg.status == "failed" ? "red" : (msg.status == "running" ? "blue" : "amber")
                        StatusPill(text: msg.status_text, tone: tone, showDot: false)
                    }
                }

                // Item 2B Flowcard Exact Turn Attribution Strip
                if !msg.flowcard_turn_id.isEmpty || !msg.flowcard_task_id.isEmpty || !msg.flowcard_missing_note.isEmpty {
                    flowcardAttributionStrip
                }

                // Long Report Human Summary Card on Top + Expandable Tech Details (03A / 03B)
                if msg.is_long_report || !msg.report_summary_headline.isEmpty {
                    longReportSummaryBlock
                } else {
                    Style3BFormattedDocumentView(
                        store: store,
                        documentId: msg.message_uid,
                        rawText: displayedBody,
                        isError: isError,
                        isStreaming: msg.streaming
                    )
                }

                // Attached Plan Proposal Card (02A -> 04A -> 02B)
                if let plan = msg.plan_card {
                    PlanProposalCardView(
                        store: store,
                        msg: msg,
                        plan: plan,
                        onOpenDetail: {
                            onOpenPlanReview?(plan, msg)
                        }
                    )
                    .id("plan:\(plan.plan_uid)")
                }

                // Message Utility Footer (Copy / Translate)
                if !msg.streaming && !msg.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(spacing: 12) {
                        Button {
                            BridgeTheme.tapLight()
                            store.copyToClipboard(msg.body, messageUid: msg.message_uid)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: store.copiedMessageUid == msg.message_uid ? "checkmark" : "doc.on.doc")
                                Text(store.copiedMessageUid == msg.message_uid ? "Đã chép" : "Chép")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(store.copiedMessageUid == msg.message_uid ? BridgeTheme.emerald : BridgeTheme.textSecondary)
                            .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)

                        if msg.translated_vi.isEmpty {
                            let trKey = msg.translation_key
                            Button {
                                BridgeTheme.tapLight()
                                store.dispatchCommand(
                                    busyKey: "tr_\(msg.message_uid)",
                                    action: "translate_text",
                                    payload: [
                                        "source_key": .string(trKey),
                                        "text": .string(msg.body)
                                    ]
                                )
                            } label: {
                                HStack(spacing: 4) {
                                    if store.isActionBusy("tr_\(msg.message_uid)") || msg.is_translating {
                                        ProgressView().scaleEffect(0.65)
                                    } else {
                                        Image(systemName: "character.bubble")
                                    }
                                    Text(msg.is_translating ? "Đang dịch..." : "Dịch tiếng Việt")
                                }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                                .frame(minHeight: 32)
                            }
                            .disabled(store.isActionBusy("tr_\(msg.message_uid)") || msg.is_translating)
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                showTranslated.toggle()
                            } label: {
                                Text(showTranslated ? "Xem bản gốc" : "Xem bản dịch")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(BridgeTheme.primaryBlue)
                                    .frame(minHeight: 32)
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
            .padding(12)
        }
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(cardBorder, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var flowcardAttributionStrip: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !msg.flowcard_step_title.isEmpty {
                Text(msg.flowcard_step_title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(BridgeTheme.textPrimary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if !msg.flowcard_code.isEmpty {
                        Text(msg.flowcard_code)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(BridgeTheme.primaryBlue)
                    }
                    if !msg.flowcard_turn_id.isEmpty, !msg.flowcard_turn_label.isEmpty {
                        Text(msg.flowcard_turn_label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BridgeTheme.textSecondary)
                    }
                    if !msg.flowcard_status_label.isEmpty {
                        let wp = BridgeTheme.toneColors(msg.flowcard_status_tone)
                        Text(msg.flowcard_status_label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(wp.fg)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(wp.bg))
                    }
                }
            }

            let fcTimes = [msg.flowcard_executed_at, msg.flowcard_result_at].filter { !$0.isEmpty }
            if !fcTimes.isEmpty {
                Text(fcTimes.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundColor(BridgeTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !msg.flowcard_task_id.isEmpty {
                Button {
                    BridgeTheme.tapLight()
                    store.navigateToWorkflowStep(msg.flowcard_task_id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right.square")
                        Text(msg.flowcard_turn_id.isEmpty ? "Mở bước" : "Mở lượt Flowcard")
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(BridgeTheme.primaryBlue)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(BridgeTheme.primaryBlueSoft))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            if !msg.flowcard_missing_note.isEmpty {
                Text(msg.flowcard_missing_note)
                    .font(.system(size: 11))
                    .foregroundColor(BridgeTheme.amber)
            }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BridgeTheme.bgSubtle))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder
    private var longReportSummaryBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if !msg.report_verdict_label.isEmpty {
                    let vp = BridgeTheme.toneColors(msg.report_verdict_tone)
                    StatusPill(text: msg.report_verdict_label, tone: msg.report_verdict_tone, showDot: false)
                        .foregroundColor(vp.fg)
                }
                if !msg.report_summary_headline.isEmpty {
                    Text(msg.report_summary_headline)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                }
            }

            if !msg.report_summary_impact.isEmpty {
                Text(msg.report_summary_impact)
                    .font(.system(size: 13))
                    .foregroundColor(BridgeTheme.textSecondary)
            }

            if !msg.report_summary_action.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "hand.point.right.fill")
                        .font(.system(size: 12))
                        .foregroundColor(BridgeTheme.amber)
                    Text(msg.report_summary_action)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(BridgeTheme.textPrimary)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.amberSoft))
            }

            Button {
                BridgeTheme.tapLight()
                withAnimation(.easeInOut(duration: 0.2)) {
                    showFullReport.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showFullReport ? "chevron.up" : "doc.text.magnifyingglass")
                        .font(.system(size: 12, weight: .semibold))
                    Text(showFullReport ? "Thu gọn chi tiết kiểm tra" : "Xem chi tiết kiểm tra (đã thu gọn)")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(BridgeTheme.primaryBlue)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.primaryBlueSoft))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)

            if showFullReport {
                Style3BFormattedDocumentView(
                    store: store,
                    documentId: msg.message_uid,
                    rawText: displayedBody,
                    isError: isError,
                    isStreaming: msg.streaming
                )
            }
        }
    }
}

// MARK: - Plan Proposal Card (02A -> 04A -> 02B)

struct PlanProposalCardView: View {
    @ObservedObject var store: MobileSyncStore
    let msg: MobileChatMessageDto
    let plan: MobilePlanCardDto
    let onOpenDetail: () -> Void

    private var isApproved: Bool { !plan.linked_task_id.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "doc.plaintext.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(BridgeTheme.primaryBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.title.isEmpty ? "Kế hoạch đề xuất" : plan.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                    Text("\(plan.steps_summary.count) bước · Phạm vi \(plan.target_paths.count) tệp")
                        .font(.system(size: 12))
                        .foregroundColor(BridgeTheme.textSecondary)
                }
                Spacer(minLength: 4)
                StatusPill(
                    text: isApproved ? "Đã tạo quy trình" : (plan.is_valid ? "Chờ phê duyệt" : "Cần kiểm tra"),
                    tone: isApproved ? "green" : (plan.is_valid ? "amber" : "red"),
                    showDot: !isApproved
                )
            }

            if !plan.objective.isEmpty {
                Text(plan.objective)
                    .font(.system(size: 13))
                    .foregroundColor(BridgeTheme.textSecondary)
                    .lineLimit(2)
            }

            if !plan.is_valid && !plan.validation_warning.isEmpty {
                Text(plan.validation_warning)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(BridgeTheme.dangerRed)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.dangerSoft))
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: isApproved ? 2 : 1),
                spacing: 8
            ) {
                Button(action: onOpenDetail) {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet.rectangle")
                        Text(isApproved ? "Xem kế hoạch" : "Xem chi tiết & Phê duyệt")
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(BridgeTheme.primaryBlue)
                    )
                }
                .buttonStyle(.plain)

                if isApproved {
                    Button {
                        BridgeTheme.tapLight()
                        store.navigateToWorkflowStep(plan.linked_task_id)
                    } label: {
                        Text("Mở \(plan.linked_task_id) ›")
                            .font(.system(size: 12.5, weight: .bold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .foregroundColor(BridgeTheme.emerald)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.emeraldSoft))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(BridgeTheme.emeraldBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(BridgeTheme.bgSubtle))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isApproved ? BridgeTheme.emeraldBorder : BridgeTheme.primaryBlueBorder, lineWidth: 1.2)
        )
    }
}

// MARK: - 04A Full Plan Review & Explicit Approval Sheet

struct PlanReviewDetailSheet: View {
    @ObservedObject var store: MobileSyncStore
    let plan: MobilePlanCardDto
    let sourceMessage: MobileChatMessageDto
    @Environment(\.dismiss) private var dismiss
    @State private var showRawMarkdown: Bool = false

    private var busyKeyStart: String { "approve_start_\(plan.plan_uid)" }
    private var busyKeyOnly: String { "approve_only_\(plan.plan_uid)" }
    private var isApproved: Bool { !plan.linked_task_id.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                StatusPill(
                                    text: isApproved ? "Đã phê duyệt · \(plan.linked_task_id)" : "Chờ quyết định phê duyệt",
                                    tone: isApproved ? "green" : "amber",
                                    showDot: !isApproved
                                )
                                Spacer()
                                if !plan.complexity.isEmpty {
                                    StatusPill(text: plan.complexity, tone: "blue", showDot: false)
                                }
                            }
                            Text(plan.title.isEmpty ? "Chi tiết kế hoạch thực thi" : plan.title)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                            if !plan.objective.isEmpty {
                                Text(plan.objective)
                                    .font(.system(size: 14))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            }
                            HStack(spacing: 8) {
                                SlotIdentityChip(slotId: plan.executor_slot)
                                SlotIdentityChip(slotId: plan.verifier_slot)
                            }
                            .padding(.top, 2)
                        }
                    }

                    if !plan.is_valid && !plan.validation_warning.isEmpty {
                        BridgeCard(background: BridgeTheme.dangerSoft, border: BridgeTheme.dangerBorder) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(BridgeTheme.dangerRed)
                                Text(plan.validation_warning)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(BridgeTheme.textPrimary)
                            }
                        }
                    }

                    // Steps Breakdown
                    if !plan.steps_summary.isEmpty {
                        BridgeCard(background: BridgeTheme.bgSurface) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Các bước thực thi (\(plan.steps_summary.count))")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                ForEach(Array(plan.steps_summary.enumerated()), id: \.offset) { idx, step in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("\(idx + 1)")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                            .frame(width: 22, height: 22)
                                            .background(Circle().fill(BridgeTheme.primaryBlueSoft))
                                        Text(step)
                                            .font(.system(size: 13))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                    }
                                }
                            }
                        }
                    }

                    // Target Paths Scope
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Phạm vi tệp được phép sửa (\(plan.target_paths.count))")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                            if plan.target_paths.isEmpty {
                                Text("Chưa chỉ định đường dẫn mục tiêu cụ thể.")
                                    .font(.system(size: 12))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            } else {
                                ForEach(plan.target_paths, id: \.self) { path in
                                    HStack(spacing: 8) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 12))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                        Text(path)
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                            .textSelection(.enabled)
                                    }
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSubtle))
                                }
                            }
                        }
                    }

                    if !plan.acceptance_scenario_vi.isEmpty || !plan.acceptance_mode.isEmpty {
                        BridgeCard(background: BridgeTheme.primaryBlueSoft, border: BridgeTheme.primaryBlueBorder) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(plan.acceptance_mode == "dev_video"
                                    ? "Nghiệm thu thực tế: Chạy dev + video mẫu (Carbon)"
                                    : (plan.acceptance_mode == "dev_only"
                                        ? "Nghiệm thu thực tế: Chạy dev không cần video (Carbon)"
                                        : "Nghiệm thu kỹ thuật: Không cần chạy npm run dev"))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(BridgeTheme.primaryBlue)
                                if !plan.acceptance_scenario_vi.isEmpty {
                                    Text(plan.acceptance_scenario_vi)
                                        .font(.system(size: 12))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    if !plan.raw_plan_markdown.isEmpty {
                        BridgeCard(background: BridgeTheme.bgSurface) {
                            VStack(alignment: .leading, spacing: 8) {
                                Button {
                                    withAnimation { showRawMarkdown.toggle() }
                                } label: {
                                    HStack {
                                        Text("Nội dung kế hoạch đầy đủ (Markdown)")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                        Spacer()
                                        Image(systemName: showRawMarkdown ? "chevron.up" : "chevron.down")
                                            .foregroundColor(BridgeTheme.textSecondary)
                                    }
                                }
                                .buttonStyle(.plain)

                                if showRawMarkdown {
                                    Style3BFormattedDocumentView(
                                        store: store,
                                        documentId: "plan-md-\(plan.plan_uid)",
                                        rawText: plan.raw_plan_markdown
                                    )
                                }
                            }
                        }
                    }

                    // Action Buttons (No auto-approve!)
                    if isApproved {
                        Button {
                            BridgeTheme.tapLight()
                            let tid = plan.linked_task_id
                            dismiss()
                            store.navigateToWorkflowStep(tid)
                        } label: {
                            Text("Đi tới Quy trình \(plan.linked_task_id) ›")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(RoundedRectangle(cornerRadius: 12).fill(BridgeTheme.emerald))
                        }
                        .buttonStyle(.plain)
                    } else {
                        VStack(spacing: 10) {
                            BusyActionButton(
                                title: "Phê duyệt & Bắt đầu quy trình",
                                systemImage: "checkmark.circle.fill",
                                isBusy: store.isActionBusy(busyKeyStart) || plan.is_approving,
                                tint: BridgeTheme.primaryBlue
                            ) {
                                store.dispatchCommand(
                                    busyKey: busyKeyStart,
                                    action: "approve_plan",
                                    payload: [
                                        "plan_uid": .string(plan.plan_uid),
                                        "raw_plan_markdown": .string(plan.raw_plan_markdown),
                                        "message_uid": .string(sourceMessage.message_uid),
                                        "message_body": .string(sourceMessage.body),
                                        "start_immediately": .bool(true)
                                    ],
                                    successToast: "Đã phê duyệt và khởi chạy quy trình."
                                ) { _ in
                                    dismiss()
                                }
                            }
                            .disabled(!plan.is_valid || store.isActionBusy(busyKeyOnly))

                            BusyActionButton(
                                title: "Chỉ tạo quy trình (chờ bấm chạy sau)",
                                systemImage: "doc.badge.plus",
                                isBusy: store.isActionBusy(busyKeyOnly),
                                tint: BridgeTheme.textSecondary
                            ) {
                                store.dispatchCommand(
                                    busyKey: busyKeyOnly,
                                    action: "approve_plan",
                                    payload: [
                                        "plan_uid": .string(plan.plan_uid),
                                        "raw_plan_markdown": .string(plan.raw_plan_markdown),
                                        "message_uid": .string(sourceMessage.message_uid),
                                        "message_body": .string(sourceMessage.body),
                                        "start_immediately": .bool(false)
                                    ],
                                    successToast: "Đã duyệt kế hoạch và tạo quy trình ở trạng thái chờ."
                                ) { _ in
                                    dismiss()
                                }
                            }
                            .disabled(!plan.is_valid || store.isActionBusy(busyKeyStart))
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Chi tiết kế hoạch (04A)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
