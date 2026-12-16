import SwiftUI
import UIKit

struct TopSyncHeaderBar: View {
    @ObservedObject var store: MobileSyncStore

    var body: some View {
        HStack(spacing: 8) {
            // Project Selector Menu (`Auto-VidiSub ▾`)
            Menu {
                ForEach(store.state.projects) { proj in
                    Button {
                        store.dispatchCommand(
                            busyKey: "select_project",
                            action: "select_project",
                            payload: ["project_id": .string(proj.project_id)]
                        )
                    } label: {
                        HStack {
                            Text(proj.name)
                            if proj.is_selected {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(store.state.active_project_name.isEmpty ? "Chọn dự án" : store.state.active_project_name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(BridgeTheme.textMuted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(BridgeTheme.bgSubtle)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(BridgeTheme.borderSubtle, lineWidth: 1))
            }
            .disabled(store.state.workflows.action_busy || store.isActionBusy("select_project"))

            // Live Tailscale `seq_id` Status Pill (`● PC · seq #1248` — tap to force full refresh!)
            Button {
                if store.endpoint == nil {
                    store.showPairingSheet = true
                } else {
                    Haptics.tapLight()
                    Task {
                        await store.forceFullRefresh()
                    }
                }
            } label: {
                syncBadgePill
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            // Active Task Quick Link Pill (`TASK-... ▾`)
            if !store.state.workflows.tasks.isEmpty {
                Menu {
                    ForEach(store.state.workflows.tasks) { task in
                        Button {
                            store.dispatchCommand(
                                busyKey: "select_task",
                                action: "select_task",
                                payload: ["task_id": .string(task.task_id)]
                            )
                        } label: {
                            Text("\(task.task_id): \(task.title)")
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(store.state.workflows.active_task_id.isEmpty ? "Tác vụ" : store.state.workflows.active_task_id)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(BridgeTheme.textSecondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(BridgeTheme.bgSubtle)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                }
                .disabled(store.state.workflows.action_busy || store.isActionBusy("select_task"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(BridgeTheme.bgSurface)
    }

    @ViewBuilder
    private var syncBadgePill: some View {
        switch store.connectionBadge {
        case .unpaired:
            StatusPill(text: "Ghép đôi PC", tone: "amber")
        case .connecting:
            StatusPill(text: "Đang nối PC...", tone: "blue")
        case .connected:
            StatusPill(text: "PC · seq #\(store.lastSeqId)", tone: "green")
        case .reconnecting:
            StatusPill(text: "Nối lại · #\(store.lastSeqId)", tone: "amber")
        }
    }
}

struct InteractionView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var composerText: String = ""
    @State private var isPinnedToBottom: Bool = true
    @State private var hasUnreadWhileScrolledUp: Bool = false
    @FocusState private var composerFocused: Bool

    private let channels: [(id: String, label: String)] = [
        ("group", "Kênh Chung"),
        ("codex", "Codex"),
        ("hydrogen", "Hydrogen"),
        ("neon", "Neon"),
        ("carbon", "Carbon"),
        ("flexible", "Flex"),
        ("agent6", "Agent 6")
    ]

    private var activeMessages: [MobileChatMessageDto] {
        if store.selectedChannel == "group" {
            return store.state.group_messages
        }
        return store.state.slots.first(where: { $0.slot_id == store.selectedChannel })?.messages ?? []
    }

    private var targetSendingSlot: MobileSlotDto? {
        let targetId = store.selectedChannel == "group" ? "codex" : store.selectedChannel
        return store.state.slots.first(where: { $0.slot_id == targetId })
    }

    private var isTargetSending: Bool {
        guard let s = targetSendingSlot else { return false }
        return s.is_busy || s.is_cancelling || store.isActionBusy("send_msg_\(s.slot_id)")
    }

    var body: some View {
        VStack(spacing: 0) {
            TopSyncHeaderBar(store: store)

            Divider().overlay(BridgeTheme.borderSubtle)

            // Horizontal Channel Selector Pills (`Kênh Chung · Codex · Hydrogen · Neon · Carbon · Flex · Agent 6`)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(channels, id: \.id) { ch in
                        let isSelected = store.selectedChannel == ch.id
                        Button {
                            guard store.selectedChannel != ch.id else { return }
                            Haptics.tapLight()
                            store.pendingFocusPlanUid = ""
                            store.pendingPlanFocusAwaitingSync = false
                            store.setDraft(composerText, for: store.selectedChannel)
                            store.selectedChannel = ch.id
                            composerText = store.draft(for: ch.id)
                        } label: {
                            Text(ch.label)
                                .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? Color.white : BridgeTheme.textSecondary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(isSelected ? BridgeTheme.primaryBlue : BridgeTheme.bgSubtle)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(isSelected ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: 1)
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

            // 60fps Coalesced Messenger ScrollView (Preserves scroll reading position when user scrolls up!)
            ScrollViewReader { proxy in
                ZStack(alignment: .bottomTrailing) {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if store.endpoint == nil {
                                unpairedPromptCard
                            } else if activeMessages.isEmpty {
                                emptyChannelCard
                            } else {
                                if store.selectedChannel != "group",
                                   let slot = targetSendingSlot,
                                   !slot.selected_session_id.isEmpty {
                                    Button {
                                        isPinnedToBottom = false
                                        store.dispatchCommand(
                                            busyKey: "older_\(slot.slot_id)",
                                            action: "load_older_history",
                                            payload: ["slot_id": .string(slot.slot_id)]
                                        )
                                    } label: {
                                        Text(store.isActionBusy("older_\(slot.slot_id)") ? "Đang tải tin cũ..." : "↑ Tải thêm lịch sử hội thoại")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(BridgeTheme.textSecondary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(BridgeTheme.bgSurface)
                                            .clipShape(Capsule())
                                            .overlay(Capsule().stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                                    }
                                    .disabled(store.isActionBusy("older_\(slot.slot_id)"))
                                }

                                ForEach(activeMessages) { msg in
                                    ChatMessageRow(store: store, msg: msg)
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
                    .background(BridgeTheme.bgShell)
                    .scrollDismissesKeyboard(.interactively)
                    .refreshable {
                        await store.forceFullRefresh()
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 12).onChanged { val in
                            // User manually scrolled upward to read history or inspect expanded file drawers
                            if val.translation.height > 18 {
                                isPinnedToBottom = false
                            }
                        }
                    )
                    .onTapGesture {
                        composerFocused = false
                    }
                    .onAppear {
                        composerText = store.draft(for: store.selectedChannel)
                        if !store.pendingFocusPlanUid.isEmpty {
                            focusPendingPlanCard(proxy)
                        } else {
                            isPinnedToBottom = true
                            hasUnreadWhileScrolledUp = false
                            scrollToBottom(proxy, animated: false)
                        }
                    }
                    .onChange(of: store.selectedChannel) { _ in
                        if !store.pendingFocusPlanUid.isEmpty {
                            focusPendingPlanCard(proxy)
                        } else {
                            isPinnedToBottom = true
                            hasUnreadWhileScrolledUp = false
                            scrollToBottom(proxy, animated: false)
                        }
                    }
                    .onChange(of: store.pendingFocusPlanSeq) { _ in
                        focusPendingPlanCard(proxy)
                    }
                    .onChange(of: store.pendingPlanFocusSyncCompletedSeq) { _ in
                        focusPendingPlanCard(proxy)
                    }
                    .onChange(of: activeMessages.last?.message_uid) { _ in
                        if !store.pendingFocusPlanUid.isEmpty {
                            focusPendingPlanCard(proxy)
                            return
                        }
                        let lastIsMine = activeMessages.last?.sender_kind == "you"
                        if isPinnedToBottom || lastIsMine {
                            isPinnedToBottom = true
                            hasUnreadWhileScrolledUp = false
                            scrollToBottom(proxy, animated: true)
                        } else {
                            hasUnreadWhileScrolledUp = true
                        }
                    }
                    .onChange(of: activeMessages.last?.body.count) { _ in
                        if activeMessages.last?.streaming == true {
                            if isPinnedToBottom {
                                scrollToBottom(proxy, animated: false)
                            } else {
                                hasUnreadWhileScrolledUp = true
                            }
                        }
                    }

                    // Floating jump-to-latest pill when user is scrolled up reading older messages
                    if !isPinnedToBottom && !activeMessages.isEmpty {
                        Button {
                            Haptics.tapLight()
                            isPinnedToBottom = true
                            hasUnreadWhileScrolledUp = false
                            scrollToBottom(proxy, animated: true)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 11, weight: .bold))
                                Text(hasUnreadWhileScrolledUp ? "Tin mới" : "Xuống cuối")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(hasUnreadWhileScrolledUp ? BridgeTheme.primaryBlue : BridgeTheme.textSecondary)
                            .clipShape(Capsule())
                            .shadow(color: Color.black.opacity(0.14), radius: 6, x: 0, y: 3)
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 14)
                        .padding(.bottom, 12)
                    }
                }
            }

            Divider().overlay(BridgeTheme.borderSubtle)

            // Bottom Composer Bar (`📋 Lập kế hoạch: BẬT/TẮT` + TextField + Send / Cancel)
            composerBar
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        if animated {
            withAnimation(.easeOut(duration: 0.16)) {
                proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
            }
        } else {
            proxy.scrollTo("BOTTOM_ANCHOR", anchor: .bottom)
        }
    }

    /// Scrolls directly to the message containing `store.pendingFocusPlanUid` (even when multiple plans exist
    /// or the user was reading an older plan). While `store.pendingPlanFocusAwaitingSync` is true (e.g. opened
    /// from a lock-screen `ntfy` push with stale cached messages), preserves `pendingFocusPlanUid` until
    /// `/api/v1/sync` succeeds, and only reports "not found" after a successful sync still lacks the card.
    private func focusPendingPlanCard(_ proxy: ScrollViewProxy) {
        let targetUid = store.pendingFocusPlanUid
        guard !targetUid.isEmpty else { return }
        let codexMsgs = store.state.slots.first(where: { $0.slot_id == "codex" })?.messages ?? activeMessages
        if let hit = codexMsgs.first(where: { $0.plan_card?.plan_uid == targetUid }) {
            store.pendingFocusPlanUid = ""
            store.pendingPlanFocusAwaitingSync = false
            isPinnedToBottom = false
            hasUnreadWhileScrolledUp = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                withAnimation(.easeInOut(duration: 0.22)) {
                    proxy.scrollTo(hit.message_uid, anchor: .top)
                }
            }
        } else if !store.pendingPlanFocusAwaitingSync {
            store.pendingFocusPlanUid = ""
            store.showToast("Không tìm thấy thẻ kế hoạch vừa thông báo trong lịch sử phiên hiện tại.", tone: "amber")
        }
    }

    private var unpairedPromptCard: some View {
        BridgeCard {
            HStack(spacing: 8) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(BridgeTheme.primaryBlue)
                Text("Ghép đôi với Bridge V2 trên máy tính PC")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(BridgeTheme.textPrimary)
            }
            Text("Mở Bridge V2 trên Windows -> Cài đặt -> 2. Kết nối để bật Đồng bộ iPhone qua Tailscale và quét mã QR một lần.")
                .font(.system(size: 13))
                .foregroundStyle(BridgeTheme.textSecondary)
            BusyActionButton(
                title: "Quét mã QR / Nhập PIN ghép đôi",
                icon: "qrcode",
                style: .primaryBlue,
                fullWidth: true
            ) {
                store.showPairingSheet = true
            }
        }
    }

    private var emptyChannelCard: some View {
        let titleText: String = {
            switch store.selectedChannel {
            case "group":
                return "Kênh Chung (Nhóm 6 Agent)"
            case "agent6":
                return "Agent 6 · Phụ trợ Độc lập (Hydrogen)"
            default:
                return "Chưa có tin nhắn trong phiên này"
            }
        }()
        let bodyText: String = {
            switch store.selectedChannel {
            case "group":
                return "Mọi phản hồi từ 6 Agent (Codex, Hydrogen, Neon, Carbon, Flex, Agent 6) hiển thị theo đúng thứ tự thời gian tại đây. Tin nhắn ở Kênh Chung gửi trực tiếp cho Codex (bật 'Gọi agent con' để nhờ Codex giao việc ngoài quy trình)."
            case "agent6":
                return "Agent 6 là phiên Hydrogen độc lập ngoài quy trình, mặc định chỉ đọc (chỉ User hoặc Codex được gọi). Chọn/kết nối phiên ở tab Đặc vụ hoặc nhắn trực tiếp bên dưới."
            default:
                return "Hãy gửi yêu cầu bên dưới hoặc mở tab Đặc vụ để chọn/tạo phiên làm việc mới."
            }
        }()
        return BridgeCard {
            Text(titleText)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(store.selectedChannel == "agent6" ? BridgeTheme.slotAccent("agent6").fg : BridgeTheme.textPrimary)
            Text(bodyText)
                .font(.system(size: 13))
                .foregroundStyle(BridgeTheme.textSecondary)
        }
    }

    private var composerBar: some View {
        let isCodexRoute = (store.selectedChannel == "group" || store.selectedChannel == "codex")
        let targetId = isCodexRoute ? "codex" : store.selectedChannel
        let slotCancelling = targetSendingSlot?.is_cancelling == true
        let globalBusy = store.state.workflows.action_busy

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if isCodexRoute {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Button {
                                Haptics.tapLight()
                                store.askCodexForPlan.toggle()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "list.clipboard")
                                        .font(.system(size: 11.5, weight: .semibold))
                                    Text(store.askCodexForPlan ? "Lập kế hoạch: BẬT" : "Lập kế hoạch: TẮT")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .foregroundStyle(store.askCodexForPlan ? BridgeTheme.emerald : BridgeTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(store.askCodexForPlan ? BridgeTheme.emeraldSoft : BridgeTheme.bgSubtle)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule().stroke(
                                        store.askCodexForPlan ? BridgeTheme.emeraldBorder : BridgeTheme.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(.plain)

                            if store.selectedChannel == "group" {
                                Button {
                                    Haptics.tapLight()
                                    store.callSubagentMode.toggle()
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "bolt.horizontal.circle")
                                            .font(.system(size: 11.5, weight: .semibold))
                                        Text(store.callSubagentMode ? "Gọi agent con: BẬT" : "Gọi agent con: TẮT")
                                            .font(.system(size: 11.5, weight: .semibold))
                                    }
                                    .foregroundStyle(store.callSubagentMode ? BridgeTheme.primaryBlue : BridgeTheme.textSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(store.callSubagentMode ? BridgeTheme.primaryBlueSoft : BridgeTheme.bgSubtle)
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule().stroke(
                                            store.callSubagentMode ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle,
                                            lineWidth: 1
                                        )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else if let s = targetSendingSlot {
                    let prefix = s.slot_id == "agent6" ? "Agent 6 · Ngoài quy trình" : s.display_name
                    StatusPill(
                        text: "\(prefix) · \(s.is_connected ? "Đã kết nối" : "Chưa kết nối")",
                        tone: s.is_connected ? "green" : "gray"
                    )
                } else if store.selectedChannel == "agent6" {
                    StatusPill(
                        text: "Agent 6 · Cần mở bản PC mới nhất",
                        tone: "amber"
                    )
                }

                Spacer()

                if isTargetSending {
                    Button {
                        guard !slotCancelling else { return }
                        Haptics.tapLight()
                        store.cancelLocalAndRemote(
                            busyKey: "send_msg_\(targetId)",
                            remoteCancelAction: "cancel_slot_turn",
                            payload: ["slot_id": .string(targetId)]
                        )
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 10))
                            Text(slotCancelling ? "Đang hủy..." : "Hủy lượt")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(BridgeTheme.dangerRed.opacity(slotCancelling ? 0.55 : 1.0))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(slotCancelling)
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField(
                    isCodexRoute ? "Nhắn cho Codex..." : "Nhắn cho \(targetSendingSlot?.display_name ?? "Agent")...",
                    text: $composerText,
                    axis: .vertical
                )
                .lineLimit(1...5)
                .font(.system(size: 14))
                .focused($composerFocused)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(BridgeTheme.bgSubtle)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                )
                .onChange(of: composerText) { newValue in
                    store.setDraft(newValue, for: store.selectedChannel)
                }

                let trimmed = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
                let canSend = !trimmed.isEmpty && !isTargetSending && !globalBusy && store.endpoint != nil

                Button {
                    guard canSend else { return }
                    Haptics.tapLight()
                    let textToSend = trimmed
                    composerText = ""
                    store.setDraft("", for: store.selectedChannel)
                    composerFocused = false
                    store.dispatchCommand(
                        busyKey: "send_msg_\(targetId)",
                        action: "send_message",
                        payload: [
                            "target": .string(store.selectedChannel),
                            "text": .string(textToSend),
                            "ask_plan": .bool(isCodexRoute && store.askCodexForPlan),
                            "call_subagent": .bool(store.selectedChannel == "group" && store.callSubagentMode)
                        ]
                    )
                } label: {
                    ZStack {
                        Circle()
                            .fill(canSend ? BridgeTheme.primaryBlue : Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255))
                            .frame(width: 36, height: 36)
                        if isTargetSending {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(BridgeTheme.bgSurface)
    }
}

struct ChatMessageRow: View {
    @ObservedObject var store: MobileSyncStore
    let msg: MobileChatMessageDto
    @State private var showVietnameseTranslation: Bool = true
    @State private var reportDetailsExpanded: Bool = false

    var body: some View {
        let isEn = store.state.language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "en"
        let timeText = msg.sent_time_label.isEmpty
            ? (isEn ? "Unknown date/time" : "Không rõ ngày giờ")
            : msg.sent_time_label
        if msg.sender_kind == "you" {
            // User bubble aligned RIGHT in Messenger `#2563EB` blue
            HStack {
                Spacer(minLength: 48)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(msg.body)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(BridgeTheme.primaryBlue)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    HStack(spacing: 8) {
                        Text("Bạn · \(timeText)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(BridgeTheme.textMuted)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            store.copyToClipboard(msg.body, messageUid: msg.message_uid)
                        } label: {
                            Text(store.copiedMessageUid == msg.message_uid ? "✓ Đã chép" : "Chép")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.textSecondary)
                                .fixedSize()
                        }
                        .buttonStyle(.plain)
                        .layoutPriority(1)
                    }
                }
            }
        } else {
            // Agent / Bridge card aligned LEFT with Style 3B Structured Dashboard layout, Verdict Pill, Copy, Translate & Plan Approval Card
            let accent = BridgeTheme.slotAccent(msg.slot_id)
            let isCopied = store.copiedMessageUid == msg.message_uid
            let translateKey = msg.translation_key
            let translating = msg.is_translating || store.isActionBusy("tr_\(msg.message_uid)")
            let displayedText = (!msg.translated_vi.isEmpty && showVietnameseTranslation)
                ? msg.translated_vi
                : msg.body
            let parsed3B = Style3BMessageParser.parse(
                messageUid: msg.message_uid,
                rawText: displayedText,
                workspacePath: store.state.active_workspace_path,
                isStreaming: msg.streaming
            )

            HStack {
                VStack(alignment: .leading, spacing: 10) {
                    // Header adapts cleanly when author is long, date+time is shown, or Dynamic Type is large
                    agentHeaderView(
                        accent: accent,
                        timeText: timeText,
                        verdict: parsed3B.verdict,
                        isCopied: isCopied,
                        translateKey: translateKey,
                        translating: translating
                    )

                    // Translation error inline banner (if sidecar translator failed)
                    if !msg.translation_error.isEmpty && msg.translated_vi.isEmpty && !translating {
                        Text("⚠️ Lỗi dịch TV: \(msg.translation_error)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(BridgeTheme.dangerRed)
                    }

                    // Item 2B: Exact Flowcard turn link strip (or step-only "Mở bước" when turn is ambiguous)
                    if !msg.flowcard_turn_id.isEmpty || !msg.flowcard_task_id.isEmpty || !msg.flowcard_missing_note.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            if !msg.flowcard_step_title.isEmpty {
                                Text(msg.flowcard_step_title)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                            }
                            if !msg.flowcard_turn_id.isEmpty {
                                HStack(spacing: 6) {
                                    if !msg.flowcard_code.isEmpty {
                                        Text(msg.flowcard_code)
                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textSecondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(BridgeTheme.bgSubtle)
                                            .clipShape(Capsule())
                                    }
                                    if !msg.flowcard_turn_label.isEmpty {
                                        Text(msg.flowcard_turn_label)
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(BridgeTheme.primaryBlue)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(BridgeTheme.primaryBlueSoft)
                                            .clipShape(Capsule())
                                    }
                                    if !msg.flowcard_status_label.isEmpty {
                                        let sp = BridgeTheme.toneColors(msg.flowcard_status_tone)
                                        Text(msg.flowcard_status_label)
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(sp.fg)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(sp.bg)
                                            .clipShape(Capsule())
                                    }
                                    Spacer(minLength: 2)
                                    if !msg.flowcard_task_id.isEmpty {
                                        Button {
                                            store.navigateToWorkflowStep(msg.flowcard_task_id)
                                        } label: {
                                            Text("Mở bước")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(BridgeTheme.primaryBlue)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                let fcTimes = [msg.flowcard_executed_at, msg.flowcard_result_at].filter { !$0.isEmpty }
                                if !fcTimes.isEmpty {
                                    Text(fcTimes.joined(separator: " · "))
                                        .font(.system(size: 11))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                }
                            } else if !msg.flowcard_task_id.isEmpty {
                                HStack(spacing: 6) {
                                    if !msg.flowcard_code.isEmpty {
                                        Text(msg.flowcard_code)
                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textSecondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(BridgeTheme.bgSubtle)
                                            .clipShape(Capsule())
                                    }
                                    Spacer(minLength: 2)
                                    Button {
                                        store.navigateToWorkflowStep(msg.flowcard_task_id)
                                    } label: {
                                        Text("Mở bước")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(BridgeTheme.primaryBlue)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            if !msg.flowcard_missing_note.isEmpty {
                                Text(msg.flowcard_missing_note)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(BridgeTheme.amber)
                            }
                        }
                        .padding(10)
                        .background(BridgeTheme.bgSubtle)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    // Body or Live Streaming Status (Item 2B Summary + Collapsible Style 3B Technical Details)
                    if displayedText.isEmpty && msg.streaming {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(msg.status_text.isEmpty ? "Đang suy luận và soạn phản hồi..." : msg.status_text)
                                .font(.system(size: 13))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                    } else if msg.is_long_report && !msg.streaming {
                        let rp = BridgeTheme.toneColors(msg.report_verdict_tone)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                if !msg.report_verdict_label.isEmpty {
                                    Text(msg.report_verdict_label)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(rp.fg)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(rp.bg)
                                        .clipShape(Capsule())
                                }
                                Text(msg.report_summary_headline)
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if !msg.report_summary_impact.isEmpty {
                                Text("Ảnh hưởng: \(msg.report_summary_impact)")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(BridgeTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if !msg.report_summary_action.isEmpty {
                                Text("Việc cần làm: \(msg.report_summary_action)")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Button {
                                reportDetailsExpanded.toggle()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: reportDetailsExpanded ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(reportDetailsExpanded ? "Thu gọn chi tiết kiểm tra" : "Xem chi tiết kiểm tra (đã thu gọn)")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundStyle(BridgeTheme.primaryBlue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(BridgeTheme.primaryBlueSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            if reportDetailsExpanded {
                                MessageStyle3BBodyView(
                                    store: store,
                                    msg: msg,
                                    displayedText: displayedText,
                                    parsed: parsed3B
                                )
                            }
                        }
                        .padding(11)
                        .background(rp.bg.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(rp.border, lineWidth: 1)
                        )
                    } else {
                        MessageStyle3BBodyView(
                            store: store,
                            msg: msg,
                            displayedText: displayedText,
                            parsed: parsed3B
                        )
                    }

                    // Inline Codex Workflow Plan Approval Card (`Bảng 1 - Phải`)
                    if let plan = msg.plan_card {
                        PlanProposalCardView(store: store, msg: msg, plan: plan)
                    }

                    // Footer metadata caption (preserves model badge when Verdict pill occupies top-right)
                    let footerParts = [
                        (parsed3B.verdict != nil && !msg.model_badge.isEmpty) ? msg.model_badge : "",
                        msg.meta
                    ].filter { !$0.isEmpty }
                    if !footerParts.isEmpty {
                        Text(footerParts.joined(separator: " · "))
                            .font(.system(size: 10.5))
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(msg.sender_kind == "error" ? BridgeTheme.dangerSoft : BridgeTheme.bgSurface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(msg.sender_kind == "error" ? BridgeTheme.dangerBorder : BridgeTheme.borderSubtle, lineWidth: 1)
                )

                Spacer(minLength: 10)
            }
        }
    }

    @ViewBuilder
    private func agentHeaderView(
        accent: (fg: Color, bg: Color, border: Color),
        timeText: String,
        verdict: Style3BVerdictBadge?,
        isCopied: Bool,
        translateKey: String,
        translating: Bool
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            // Single-row compact layout when author + date/time + buttons fit without truncation
            HStack(spacing: 6) {
                authorBadgeView(accent: accent, singleLine: true)
                Text(timeText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(BridgeTheme.textMuted)
                    .fixedSize()
                if verdict == nil && !msg.model_badge.isEmpty {
                    modelBadgeView(singleLine: true)
                }
                if !msg.body.isEmpty && !msg.streaming {
                    translateButton(translateKey: translateKey, translating: translating)
                        .fixedSize()
                }
                copyButton(isCopied: isCopied)
                    .fixedSize()
                Spacer(minLength: 2)
                if let v = verdict {
                    verdictBadgeView(v)
                        .fixedSize()
                }
            }

            // Two-row fallback for long agent names, wider date+time, or large Dynamic Type
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 6) {
                    authorBadgeView(accent: accent, singleLine: false)
                    Spacer(minLength: 4)
                    if let v = verdict {
                        verdictBadgeView(v)
                            .fixedSize()
                    } else if !msg.model_badge.isEmpty {
                        modelBadgeView(singleLine: false)
                    }
                }
                HStack(spacing: 6) {
                    Text(timeText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(BridgeTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if !msg.body.isEmpty && !msg.streaming {
                        translateButton(translateKey: translateKey, translating: translating)
                            .fixedSize()
                    }
                    copyButton(isCopied: isCopied)
                        .fixedSize()
                }
            }
        }
    }

    @ViewBuilder
    private func authorBadgeView(accent: (fg: Color, bg: Color, border: Color), singleLine: Bool) -> some View {
        Text(msg.author.isEmpty ? msg.slot_id.capitalized : msg.author)
            .font(.system(size: 11.5, weight: .bold))
            .foregroundStyle(accent.fg)
            .lineLimit(singleLine ? 1 : 2)
            .fixedSize(horizontal: singleLine, vertical: !singleLine)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(accent.bg)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(accent.border, lineWidth: 1))
    }

    @ViewBuilder
    private func modelBadgeView(singleLine: Bool) -> some View {
        Text(msg.model_badge)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(BridgeTheme.textSecondary)
            .lineLimit(singleLine ? 1 : 2)
            .fixedSize(horizontal: singleLine, vertical: !singleLine)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(BridgeTheme.bgSubtle)
            .clipShape(Capsule())
    }

    @ViewBuilder
    private func translateButton(translateKey: String, translating: Bool) -> some View {
        Button {
            if !msg.translated_vi.isEmpty {
                showVietnameseTranslation.toggle()
            } else {
                showVietnameseTranslation = true
                store.dispatchCommand(
                    busyKey: "tr_\(msg.message_uid)",
                    action: "translate_text",
                    payload: [
                        "source_key": .string(translateKey),
                        "text": .string(msg.body)
                    ]
                )
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe")
                    .font(.system(size: 11))
                Text(translating ? "Đang dịch..." : (!msg.translated_vi.isEmpty && showVietnameseTranslation ? "Bản gốc" : "Dịch TV"))
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(BridgeTheme.primaryBlue)
            .padding(.horizontal, 9)
            .frame(minHeight: 34)
            .background(BridgeTheme.primaryBlueSoft)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(translating)
    }

    @ViewBuilder
    private func copyButton(isCopied: Bool) -> some View {
        Button {
            let contentToCopy = (!msg.translated_vi.isEmpty && showVietnameseTranslation)
                ? msg.translated_vi
                : msg.body
            store.copyToClipboard(contentToCopy, messageUid: msg.message_uid)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10.5))
                Text(isCopied ? "Đã chép" : "Chép")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(isCopied ? BridgeTheme.emerald : BridgeTheme.textSecondary)
            .padding(.horizontal, 9)
            .frame(minHeight: 34)
            .background(isCopied ? BridgeTheme.emeraldSoft : BridgeTheme.bgSubtle)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func verdictBadgeView(_ v: Style3BVerdictBadge) -> some View {
        let vp = BridgeTheme.toneColors(v.tone)
        HStack(spacing: 3.5) {
            Image(systemName: v.iconName)
                .font(.system(size: 10, weight: .bold))
            Text(v.displayText)
                .font(.system(size: 11, weight: .bold))
                .lineLimit(1)
        }
        .foregroundStyle(vp.fg)
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(vp.bg)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(vp.border, lineWidth: 1))
    }
}

struct PlanProposalCardView: View {
    @ObservedObject var store: MobileSyncStore
    let msg: MobileChatMessageDto
    let plan: MobilePlanCardDto

    var body: some View {
        let busyKeyStart = "plan_start_\(plan.plan_uid)"
        let busyKeyOnly = "plan_only_\(plan.plan_uid)"
        let isApproving = plan.is_approving
            || store.isActionBusy(busyKeyStart)
            || store.isActionBusy(busyKeyOnly)
            || store.state.workflows.action_busy

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Kế hoạch Quy trình (DAG · \(max(3, plan.steps_summary.count)) Bước)")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(BridgeTheme.textPrimary)
                Spacer()
                if !plan.linked_task_id.isEmpty {
                    StatusPill(text: plan.linked_task_id, tone: "green")
                }
            }

            Text(plan.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(BridgeTheme.primaryBlue)

            if !plan.steps_summary.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(plan.steps_summary.enumerated()), id: \.offset) { idx, stepLine in
                        Text("\(idx == 0 ? "" : "→ ")\(idx + 1). \(stepLine)")
                            .font(.system(size: 12.5))
                            .foregroundStyle(BridgeTheme.textSecondary)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("1. Thực thi (\(plan.executor_slot.capitalized))")
                    Text("→ 2. Kiểm chứng Độc lập (\(plan.verifier_slot.capitalized))")
                    Text("→ 3. Duyệt kỹ thuật (Codex)")
                }
                .font(.system(size: 12.5))
                .foregroundStyle(BridgeTheme.textSecondary)
            }

            if !plan.target_paths.isEmpty {
                Text("Phạm vi: \(plan.target_paths.joined(separator: ", "))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(BridgeTheme.textMuted)
            }

            if !plan.is_valid && !plan.validation_warning.isEmpty {
                Text("⚠️ \(plan.validation_warning)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(BridgeTheme.dangerRed)
            } else if !plan.linked_task_id.isEmpty {
                BusyActionButton(
                    title: "Mở Quy trình \(plan.linked_task_id)",
                    icon: "arrow.right.circle",
                    style: .outline,
                    fullWidth: true
                ) {
                    store.selectedTab = 1
                }
            } else {
                VStack(spacing: 8) {
                    BusyActionButton(
                        title: "✓ Duyệt & Bắt đầu Quy trình",
                        busyTitle: "Đang khởi tạo quy trình...",
                        style: .primaryBlue,
                        isBusy: isApproving,
                        isEnabled: plan.is_valid && !isApproving,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: busyKeyStart,
                            action: "approve_plan",
                            payload: [
                                "plan_uid": .string(plan.plan_uid),
                                "raw_plan_markdown": .string(plan.raw_plan_markdown),
                                "message_uid": .string(msg.message_uid),
                                "message_body": .string(msg.body),
                                "start_immediately": .bool(true)
                            ]
                        ) { _ in
                            store.selectedTab = 1
                        }
                    }

                    BusyActionButton(
                        title: "Chỉ tạo Kế hoạch (Xem DAG)",
                        busyTitle: "Đang tạo sơ đồ DAG...",
                        style: .outline,
                        isBusy: isApproving,
                        isEnabled: plan.is_valid && !isApproving,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: busyKeyOnly,
                            action: "approve_plan",
                            payload: [
                                "plan_uid": .string(plan.plan_uid),
                                "raw_plan_markdown": .string(plan.raw_plan_markdown),
                                "message_uid": .string(msg.message_uid),
                                "message_body": .string(msg.body),
                                "start_immediately": .bool(false)
                            ]
                        ) { _ in
                            store.selectedTab = 1
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(BridgeTheme.bgShell)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1)
        )
    }
}
