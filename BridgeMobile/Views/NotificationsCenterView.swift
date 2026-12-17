import SwiftUI

// MARK: - Phase 5: Notification Center, Detail, Overlays & Settings (NOTIF-02..10)

struct NotificationsCenterView: View {
    enum CenterFilterTab: String, CaseIterable {
        case all = "Tất cả"
        case actionRequired = "Cần xử lý"
    }

    @ObservedObject var store: MobileSyncStore
    @ObservedObject var notifCenter: NotificationCenterStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: CenterFilterTab = .all
    @State private var searchQuery: String = ""
    @State private var inspectedItem: BridgeNotificationItem? = nil
    @State private var unavailableItem: BridgeNotificationItem? = nil
    @State private var showSettingsSheet: Bool = false

    init(store: MobileSyncStore) {
        self.store = store
        self._notifCenter = ObservedObject(wrappedValue: store.notificationCenter)
    }

    private var filteredItems: [BridgeNotificationItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return notifCenter.items.filter { item in
            if selectedTab == .actionRequired && item.resolution != .pendingAction {
                return false
            }
            if q.isEmpty { return true }
            return item.title.lowercased().contains(q)
                || item.body.lowercased().contains(q)
                || item.targetTaskId.lowercased().contains(q)
                || item.category.displayLabel.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Header Segment + Mark All Read (NOTIF-02 / NOTIF-03)
                VStack(spacing: 10) {
                    Picker("Bộ lọc thông báo", selection: $selectedTab) {
                        Text("Tất cả").tag(CenterFilterTab.all)
                        Text("Cần xử lý (\(notifCenter.pendingActionCount))").tag(CenterFilterTab.actionRequired)
                    }
                    .pickerStyle(.segmented)

                    BridgeSearchField(placeholder: "Tìm thông báo, mã TASK hoặc nội dung...", text: $searchQuery)

                    HStack {
                        Text(selectedTab == .actionRequired
                             ? "Yêu cầu chờ bạn duyệt hoặc xử lý giữ nguyên đến khi hoàn tất."
                             : "\(notifCenter.unreadCount) chưa đọc · \(notifCenter.pendingActionCount) cần xử lý")
                            .font(.system(size: 11.5))
                            .foregroundColor(BridgeTheme.textSecondary)
                        Spacer()
                        if notifCenter.unreadCount > 0 {
                            Button("Đọc tất cả") {
                                BridgeTheme.tapLight()
                                notifCenter.markAllRead()
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(BridgeTheme.bgSurface)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(BridgeTheme.borderSubtle).frame(height: 1)
                }

                ScrollView {
                    VStack(spacing: 10) {
                        if filteredItems.isEmpty {
                            BridgeEmptyStateCard(
                                icon: selectedTab == .actionRequired ? "checkmark.seal" : "bell.slash",
                                title: selectedTab == .actionRequired ? "Không còn việc cần xử lý" : "Chưa có thông báo nào",
                                message: selectedTab == .actionRequired
                                    ? "Mọi kế hoạch, quyền ghi và bước cần duyệt đã được xử lý xong."
                                    : "Các kế hoạch mới, kết quả kiểm chứng và cảnh báo quan trọng sẽ xuất hiện tại đây."
                            )
                        } else {
                            ForEach(filteredItems) { item in
                                NotificationCenterRowCard(item: item) {
                                    BridgeTheme.tapLight()
                                    notifCenter.markRead(item.id)
                                    inspectedItem = item
                                }
                            }
                        }
                    }
                    .padding(14)
                }
                .background(BridgeTheme.bgCanvas)
            }
            .navigationTitle("Trung tâm Thông báo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showSettingsSheet = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
            .sheet(item: $inspectedItem) { item in
                NotificationDetailSheetView(
                    store: store,
                    notifCenter: notifCenter,
                    item: item,
                    onNavigate: { targetItem in
                        inspectedItem = nil
                        openNotificationTarget(targetItem)
                    }
                )
            }
            .sheet(item: $unavailableItem) { item in
                UnavailableNotificationTargetSheet(item: item) {
                    unavailableItem = nil
                }
            }
            .sheet(isPresented: $showSettingsSheet) {
                NavigationStack {
                    NotificationDetailedSettingsView(store: store)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Xong") { showSettingsSheet = false }
                            }
                        }
                }
            }
        }
    }

    private func openNotificationTarget(_ item: BridgeNotificationItem) {
        if !item.targetPlanUid.isEmpty {
            let existsInGroup = store.state.group_messages.contains { $0.plan_card?.plan_uid == item.targetPlanUid }
            let existsInCodex = store.state.slots.first(where: { $0.slot_id == "codex" })?.messages.contains { $0.plan_card?.plan_uid == item.targetPlanUid } ?? false
            if existsInGroup || existsInCodex {
                dismiss()
                store.navigateToPlanCard(item.targetPlanUid)
            } else {
                notifCenter.markUnavailable(item.id)
                unavailableItem = item
            }
            return
        }

        if !item.targetTaskId.isEmpty {
            let exists = store.state.workflows.tasks.contains { $0.task_id == item.targetTaskId }
                || store.state.workflows.active_task_id == item.targetTaskId
            if exists {
                dismiss()
                store.navigateToWorkflowStep(item.targetTaskId)
            } else {
                notifCenter.markUnavailable(item.id)
                unavailableItem = item
            }
            return
        }

        if (0...4).contains(item.targetPage) {
            dismiss()
            store.selectedTab = item.targetPage
            if item.targetPage == 0 {
                let ids = ["codex", "hydrogen", "neon", "carbon", "flexible", "agent6"]
                if (0..<ids.count).contains(item.targetSlot) {
                    store.selectedChannel = ids[item.targetSlot]
                } else {
                    store.selectedChannel = "group"
                }
            }
            return
        }

        notifCenter.markUnavailable(item.id)
        unavailableItem = item
    }
}

private struct NotificationCenterRowCard: View {
    let item: BridgeNotificationItem
    let onTap: () -> Void

    private var iconAndColor: (icon: String, fg: Color, bg: Color) {
        switch item.level {
        case .n4Critical:
            return ("exclamationmark.octagon.fill", BridgeTheme.dangerRed, BridgeTheme.dangerSoft)
        case .n3DecisionRequired:
            return ("hand.raised.fill", BridgeTheme.amber, BridgeTheme.amberSoft)
        case .n2ImportantResult:
            return ("checkmark.bubble.fill", BridgeTheme.primaryBlue, BridgeTheme.primaryBlueSoft)
        default:
            return ("bell.fill", BridgeTheme.textSecondary, BridgeTheme.bgSubtle)
        }
    }

    var body: some View {
        let ic = iconAndColor
        let resTone: String = {
            switch item.resolution {
            case .pendingAction: return "amber"
            case .resolvedOnPC: return "green"
            case .resolvedLocal: return "blue"
            case .expiredOrUnavailable, .infoOnly: return "gray"
            }
        }()

        Button(action: onTap) {
            BridgeCard(
                background: item.isRead ? BridgeTheme.bgSurface : Color(red: 248 / 255, green: 250 / 255, blue: 255 / 255),
                border: item.resolution == .pendingAction ? BridgeTheme.amberBorder : BridgeTheme.borderSubtle
            ) {
                HStack(alignment: .top, spacing: 11) {
                    Circle()
                        .fill(ic.bg)
                        .frame(width: 38, height: 38)
                        .overlay(
                            Image(systemName: ic.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(ic.fg)
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if !item.isRead {
                                Circle()
                                    .fill(BridgeTheme.primaryBlue)
                                    .frame(width: 7, height: 7)
                            }
                            Text(item.title)
                                .font(.system(size: 14, weight: item.isRead ? .semibold : .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Text(Self.formatRelativeTime(item.createdAtMs))
                                .font(.system(size: 11))
                                .foregroundColor(BridgeTheme.textMuted)
                        }

                        if !item.body.isEmpty {
                            Text(item.body)
                                .font(.system(size: 12.5))
                                .foregroundColor(BridgeTheme.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }

                        HStack(spacing: 6) {
                            StatusPill(text: item.category.displayLabel, tone: "blue", showDot: false)
                            StatusPill(text: item.resolution.label, tone: resTone, showDot: item.resolution == .pendingAction)
                            if !item.targetTaskId.isEmpty {
                                Text(item.targetTaskId)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundColor(BridgeTheme.textMuted)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private static func formatRelativeTime(_ ms: Int64) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

// MARK: - NOTIF-04 Notification Detail Sheet (Marks isRead Only, Never Auto-Approves!)

struct NotificationDetailSheetView: View {
    @ObservedObject var store: MobileSyncStore
    @ObservedObject var notifCenter: NotificationCenterStore
    let item: BridgeNotificationItem
    let onNavigate: (BridgeNotificationItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        HStack {
                            StatusPill(text: item.level.shortBadge, tone: item.level == .n4Critical ? "red" : (item.level == .n3DecisionRequired ? "amber" : "blue"), showDot: true)
                            Spacer()
                            StatusPill(text: item.resolution.label, tone: item.resolution == .resolvedOnPC ? "green" : (item.resolution == .pendingAction ? "amber" : "gray"), showDot: false)
                        }

                        Text(item.title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)

                        if !item.body.isEmpty {
                            Text(item.body)
                                .font(.system(size: 14))
                                .foregroundColor(BridgeTheme.textSecondary)
                                .textSelection(.enabled)
                        }

                        if !item.resolvedNote.isEmpty {
                            Text(item.resolvedNote)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(BridgeTheme.emerald)
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.emeraldSoft))
                        }
                    }

                    BridgeCard(background: BridgeTheme.bgSurface) {
                        Text("Thông tin định tuyến")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        Text("Nhóm: \(item.category.displayLabel)")
                            .font(.system(size: 12.5))
                            .foregroundColor(BridgeTheme.textSecondary)
                        if !item.targetTaskId.isEmpty {
                            Text("Quy trình liên quan: \(item.targetTaskId)")
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundColor(BridgeTheme.primaryBlue)
                        }
                        if !item.targetPlanUid.isEmpty {
                            Text("Mã kế hoạch: \(item.targetPlanUid)")
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundColor(BridgeTheme.primaryBlue)
                        }
                    }

                    if item.resolution != .expiredOrUnavailable && (!item.targetTaskId.isEmpty || !item.targetPlanUid.isEmpty || item.targetPage >= 0) {
                        BusyActionButton(
                            title: "Mở đúng vị trí liên quan",
                            icon: "arrow.up.forward.app.fill",
                            style: .primaryBlue,
                            fullWidth: true
                        ) {
                            onNavigate(item)
                        }
                    }

                    if item.resolution == .pendingAction {
                        BusyActionButton(
                            title: "Đánh dấu đã xem / tự xử lý xong",
                            icon: "checkmark",
                            style: .outline,
                            fullWidth: true
                        ) {
                            notifCenter.markResolvedLocal(item.id)
                            dismiss()
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Chi tiết thông báo (04)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - NOTIF-10B Unavailable Target Explanation Sheet

struct UnavailableNotificationTargetSheet: View {
    let item: BridgeNotificationItem
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "tray.fill")
                    .font(.system(size: 40))
                    .foregroundColor(BridgeTheme.textMuted)
                    .padding(.top, 28)

                Text("Nội dung đích không còn khả dụng")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)

                Text("Kế hoạch hoặc quy trình gắn với thông báo \"\(item.title)\" đã hoàn tất, đã đóng hoặc không còn trong danh sách đang hoạt động trên PC.")
                    .font(.system(size: 13.5))
                    .foregroundColor(BridgeTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)

                BusyActionButton(title: "Đã hiểu", style: .primaryBlue, fullWidth: true) {
                    onClose()
                }
                .padding(.horizontal, 24)

                Spacer()
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Trạng thái thông báo")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - NOTIF-08 & NOTIF-09 Detailed Notification & Quiet Hours Settings View

struct NotificationDetailedSettingsView: View {
    @ObservedObject var store: MobileSyncStore
    @ObservedObject var notifCenter: NotificationCenterStore

    init(store: MobileSyncStore) {
        self.store = store
        self._notifCenter = ObservedObject(wrappedValue: store.notificationCenter)
    }

    var body: some View {
        List {
            Section("Điều khiển chung (Đồng bộ với Bridge PC)") {
                Toggle("Bật thông báo trong app", isOn: Binding(
                    get: { store.state.settings.notifications_enabled && notifCenter.preferences.inAppBannersEnabled },
                    set: { val in
                        notifCenter.preferences.inAppBannersEnabled = val
                        notifCenter.savePreferences()
                        store.dispatchCommand(
                            busyKey: "notif_master",
                            action: "update_app_setting",
                            payload: ["key": .string("notifications_enabled"), "value": .string(val ? "true" : "false")]
                        )
                    }
                ))

                Toggle("Âm thanh & Rung cho mục cần xử lý", isOn: Binding(
                    get: { store.state.settings.sound_notifications_enabled },
                    set: { val in
                        store.dispatchCommand(
                            busyKey: "notif_sound",
                            action: "update_app_setting",
                            payload: ["key": .string("sound_notifications_enabled"), "value": .string(val ? "true" : "false")]
                        )
                    }
                ))
            }

            Section("Phân loại nhận thông báo (N1 – N4)") {
                Toggle("Kế hoạch mới cần duyệt (N3)", isOn: bindingPref(\.allowPlanProposals))
                Toggle("Quyền ghi & Mở rộng phạm vi (N3)", isOn: bindingPref(\.allowPermissionsAndScope))
                Toggle("Nghiệm thu & Hoàn tất quy trình (N3)", isOn: bindingPref(\.allowAcceptanceAndCompletion))
                Toggle("Trả lời trực tiếp từ Agent (N2)", isOn: bindingPref(\.allowDirectReplies))
                Toggle("Tiến độ & Kết quả bước (N1/N2)", isOn: bindingPref(\.allowWorkflowProgress))
                Toggle("Cảnh báo ngân sách & Kết nối (N4)", isOn: bindingPref(\.allowBudgetAndSystem))
                Toggle("Lưu cả hoạt động nội bộ (N0)", isOn: bindingPref(\.allowInternalInCenter))
            }

            Section("Giờ yên tĩnh (NOTIF-09)") {
                Toggle("Bật giờ yên tĩnh (tắt banner thông thường)", isOn: bindingPref(\.quietHoursEnabled))
                if notifCenter.preferences.quietHoursEnabled {
                    Stepper("Bắt đầu: \(notifCenter.preferences.quietStartHour):00", value: bindingIntPref(\.quietStartHour), in: 0...23)
                    Stepper("Kết thúc: \(notifCenter.preferences.quietEndHour):00", value: bindingIntPref(\.quietEndHour), in: 0...23)
                    Toggle("Vẫn báo sự cố nghiêm trọng (N4)", isOn: bindingPref(\.quietAllowCriticalN4))
                }
            }

            Section("Màn hình khóa (ntfy)") {
                HStack {
                    Text("Kênh ntfy trên PC")
                    Spacer()
                    Text(store.state.settings.mobile_ntfy_enabled ? "Đang bật" : "Đang tắt")
                        .foregroundColor(store.state.settings.mobile_ntfy_enabled ? BridgeTheme.emerald : BridgeTheme.textMuted)
                }
                Button("Gửi thông báo đẩy thử (Test Push)") {
                    store.dispatchCommand(busyKey: "test_push_notif", action: "test_mobile_push")
                }
            }

            Section {
                Button("Khôi phục cài đặt thông báo mặc định") {
                    notifCenter.resetPreferencesToDefault()
                }
            }
        }
        .navigationTitle("Cài đặt Thông báo (08/09)")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bindingPref(_ keyPath: WritableKeyPath<NotificationPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { notifCenter.preferences[keyPath: keyPath] },
            set: { newVal in
                notifCenter.preferences[keyPath: keyPath] = newVal
                notifCenter.savePreferences()
            }
        )
    }

    private func bindingIntPref(_ keyPath: WritableKeyPath<NotificationPreferences, Int>) -> Binding<Int> {
        Binding(
            get: { notifCenter.preferences[keyPath: keyPath] },
            set: { newVal in
                notifCenter.preferences[keyPath: keyPath] = newVal
                notifCenter.savePreferences()
            }
        )
    }
}

// MARK: - NOTIF-05A / 05B Separate In-App Notification Banner (5 Variants)

struct InAppNotificationBannerOverlay: View {
    let banner: NotificationBannerPayload
    let onTap: () -> Void
    let onDismiss: () -> Void

    private var styleColors: (icon: String, fg: Color, bg: Color, border: Color, tag: String) {
        switch banner.variant {
        case .criticalAlert:
            return ("exclamationmark.octagon.fill", BridgeTheme.dangerRed, BridgeTheme.dangerSoft, BridgeTheme.dangerBorder, "Khẩn cấp · N4")
        case .decisionRequired:
            return ("hand.raised.fill", BridgeTheme.amber, BridgeTheme.amberSoft, BridgeTheme.amberBorder, "Cần quyết định · N3")
        case .coalescedReconnect:
            return ("tray.full.fill", BridgeTheme.primaryBlue, BridgeTheme.primaryBlueSoft, BridgeTheme.primaryBlueBorder, "Tổng hợp kết nối lại")
        case .pcSyncedResolution:
            return ("checkmark.circle.fill", BridgeTheme.emerald, BridgeTheme.emeraldSoft, BridgeTheme.emeraldBorder, "Đồng bộ từ PC")
        case .infoOrResult:
            return ("bell.fill", BridgeTheme.primaryBlue, Color.white, BridgeTheme.primaryBlueBorder, "Kết quả mới")
        }
    }

    var body: some View {
        let s = styleColors
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(s.bg)
                .frame(width: 34, height: 34)
                .overlay(
                    Image(systemName: s.icon)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(s.fg)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(s.tag)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(s.fg)
                Text(banner.title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                    .lineLimit(1)
                if !banner.body.isEmpty {
                    Text(banner.body)
                        .font(.system(size: 12))
                        .foregroundColor(BridgeTheme.textSecondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(BridgeTheme.textMuted)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(s.border, lineWidth: 1.4)
        )
        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 4)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

// MARK: - NOTIF-06 Transient Action Toast Feedback (Strictly Separate from Event Notifications)

struct ActionToastOverlay: View {
    let message: String
    let tone: String
    let onTap: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        let p = BridgeTheme.toneColors(tone)
        HStack(spacing: 8) {
            Circle()
                .fill(p.fg)
                .frame(width: 7, height: 7)
            Text(message)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(BridgeTheme.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(BridgeTheme.textMuted)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.white)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(p.border, lineWidth: 1.2))
        .shadow(color: Color.black.opacity(0.08), radius: 8, y: 3)
        .padding(.horizontal, 24)
        .padding(.bottom, 64)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}
