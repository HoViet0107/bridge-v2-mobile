import Foundation
import SwiftUI

// MARK: - Phase 5: Notification Classification, Persistence, Anti-Storm & Reconciliation

enum BridgeNotificationLevel: String, Codable, Equatable {
    case n0Internal = "N0"
    case n1Info = "N1"
    case n2ImportantResult = "N2"
    case n3DecisionRequired = "N3"
    case n4Critical = "N4"

    var priorityRank: Int {
        switch self {
        case .n4Critical: return 4
        case .n3DecisionRequired: return 3
        case .n2ImportantResult: return 2
        case .n1Info: return 1
        case .n0Internal: return 0
        }
    }

    var shortBadge: String {
        switch self {
        case .n4Critical: return "N4 · Nghiêm trọng"
        case .n3DecisionRequired: return "N3 · Cần quyết định"
        case .n2ImportantResult: return "N2 · Kết quả"
        case .n1Info: return "N1 · Thông tin"
        case .n0Internal: return "N0 · Nội bộ"
        }
    }
}

enum BridgeNotificationCategory: String, Codable, Equatable {
    case agentReply
    case planProposal
    case permissionScope
    case acceptance
    case workflowProgress
    case budgetAndSystem
    case connectionHealth

    var displayLabel: String {
        switch self {
        case .agentReply: return "Trả lời từ Agent"
        case .planProposal: return "Kế hoạch mới"
        case .permissionScope: return "Quyền ghi & Phạm vi"
        case .acceptance: return "Nghiệm thu"
        case .workflowProgress: return "Tiến độ Quy trình"
        case .budgetAndSystem: return "Ngân sách & Hệ thống"
        case .connectionHealth: return "Kết nối PC"
        }
    }
}

enum BridgeNotificationResolution: String, Codable, Equatable {
    case infoOnly
    case pendingAction
    case resolvedLocal
    case resolvedOnPC
    case expiredOrUnavailable

    var isPendingAction: Bool { self == .pendingAction }

    var label: String {
        switch self {
        case .infoOnly: return "Thông tin"
        case .pendingAction: return "Cần xử lý"
        case .resolvedLocal: return "Đã xử lý"
        case .resolvedOnPC: return "Đã xử lý từ PC"
        case .expiredOrUnavailable: return "Không còn khả dụng"
        }
    }
}

struct BridgeNotificationItem: Codable, Equatable, Identifiable {
    var id: String
    var semanticKey: String
    var seqId: UInt64
    var level: BridgeNotificationLevel
    var category: BridgeNotificationCategory
    var title: String
    var body: String
    var tone: String
    var createdAtMs: Int64
    var isRead: Bool
    var resolution: BridgeNotificationResolution
    var resolvedNote: String
    var targetPage: Int
    var targetSlot: Int
    var targetTaskId: String
    var targetPlanUid: String
    var isCoalescedSummary: Bool
}

struct NotificationPreferences: Codable, Equatable {
    var inAppBannersEnabled: Bool = true
    var allowDirectReplies: Bool = true
    var allowPlanProposals: Bool = true
    var allowPermissionsAndScope: Bool = true
    var allowAcceptanceAndCompletion: Bool = true
    var allowWorkflowProgress: Bool = true
    var allowBudgetAndSystem: Bool = true
    var allowInternalInCenter: Bool = false
    var quietHoursEnabled: Bool = false
    var quietStartHour: Int = 23
    var quietEndHour: Int = 7
    var quietAllowCriticalN4: Bool = true
}

enum NotificationBannerVariant: String, Equatable {
    case infoOrResult
    case decisionRequired
    case criticalAlert
    case coalescedReconnect
    case pcSyncedResolution
}

struct NotificationBannerPayload: Identifiable, Equatable {
    var id: String
    var variant: NotificationBannerVariant
    var level: BridgeNotificationLevel
    var title: String
    var body: String
    var targetPage: Int
    var targetSlot: Int
    var targetTaskId: String
    var targetPlanUid: String
    var notificationItemId: String?
}

@MainActor
final class NotificationCenterStore: ObservableObject {
    @Published var items: [BridgeNotificationItem] = []
    @Published var preferences: NotificationPreferences = NotificationPreferences()
    @Published var activeBanner: NotificationBannerPayload? = nil

    private var bannerQueue: [NotificationBannerPayload] = []
    private var bannerDismissTask: Task<Void, Never>?
    private var lastIngestedSeqId: UInt64 = 0

    private let itemsFileURL: URL
    private let prefsFileURL: URL

    init() {
        let fm = FileManager.default
        let appSupport = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fm.temporaryDirectory
        let dir = appSupport.appendingPathComponent("BridgeMobileCache", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.itemsFileURL = dir.appendingPathComponent("notifications_v1.json")
        self.prefsFileURL = dir.appendingPathComponent("notification_prefs_v1.json")
        loadFromDisk()
    }

    // MARK: - Live Counters for Bell Icon (NOTIF-01)

    var unreadCount: Int {
        items.filter { !$0.isRead }.count
    }

    var pendingActionCount: Int {
        items.filter { $0.resolution == .pendingAction }.count
    }

    var hasCriticalUnread: Bool {
        items.contains { !$0.isRead && $0.level == .n4Critical }
    }

    var badgeCountForHeader: Int {
        pendingActionCount > 0 ? pendingActionCount : unreadCount
    }

    // MARK: - Quiet Hours Evaluator (NOTIF-09)

    func isCurrentlyQuietHours(at date: Date = Date()) -> Bool {
        guard preferences.quietHoursEnabled else { return false }
        let hour = Calendar.current.component(.hour, from: date)
        let start = preferences.quietStartHour
        let end = preferences.quietEndHour
        if start == end { return false }
        if start < end {
            return hour >= start && hour < end
        } else {
            return hour >= start || hour < end
        }
    }

    // MARK: - Classify & Ingest Incoming Sync Events (NOTIF-05 / NOTIF-10A)

    func ingest(
        events: [MobileSyncEventDto],
        baselineSeq: UInt64,
        latestState: MobileSyncStateDto?,
        masterEnabled: Bool,
        soundEnabled: Bool
    ) {
        let relevant = events.filter {
            $0.seq_id > max(baselineSeq, lastIngestedSeqId) && ($0.notification != nil || $0.kind == "notification")
        }
        guard !relevant.isEmpty else {
            if let st = latestState { reconcile(against: st) }
            return
        }

        if let maxSeq = relevant.map({ $0.seq_id }).max() {
            lastIngestedSeqId = max(lastIngestedSeqId, maxSeq)
        }

        var newlyInsertedForBanner: [BridgeNotificationItem] = []

        for ev in relevant {
            let title = (ev.notification?.title ?? ev.title).trimmingCharacters(in: .whitespacesAndNewlines)
            let body = (ev.notification?.body ?? ev.body).trimmingCharacters(in: .whitespacesAndNewlines)
            let tone = ev.notification?.tone ?? ev.tone
            let tPage = ev.notification?.target_page ?? ev.target_page
            let tSlot = ev.notification?.target_slot ?? ev.target_slot
            let tTask = (ev.notification?.target_task_id ?? nil) ?? ev.target_task_id
            let tPlan = (ev.notification?.target_plan_uid ?? nil) ?? ev.target_plan_uid
            let allowSound = (ev.notification?.allow_sound_and_lockscreen ?? nil) ?? ev.allow_sound_and_lockscreen

            guard !title.isEmpty || !body.isEmpty else { continue }

            let (level, category, isActionable) = classify(
                title: title,
                body: body,
                tone: tone,
                targetTaskId: tTask,
                targetPlanUid: tPlan,
                allowSoundAndLockscreen: allowSound
            )

            if level == .n0Internal && !preferences.allowInternalInCenter {
                continue
            }

            guard isCategoryEnabled(category) || level == .n4Critical else { continue }

            let semKey = semanticKeyFor(
                category: category,
                taskId: tTask,
                planUid: tPlan,
                title: title,
                body: body
            )

            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            let item = BridgeNotificationItem(
                id: UUID().uuidString,
                semanticKey: semKey,
                seqId: ev.seq_id,
                level: level,
                category: category,
                title: title.isEmpty ? "Cập nhật từ Bridge V2" : title,
                body: body,
                tone: tone,
                createdAtMs: nowMs,
                isRead: false,
                resolution: isActionable ? .pendingAction : .infoOnly,
                resolvedNote: "",
                targetPage: tPage,
                targetSlot: tSlot,
                targetTaskId: tTask,
                targetPlanUid: tPlan,
                isCoalescedSummary: false
            )

            upsertSemanticItem(item)

            if level.priorityRank >= BridgeNotificationLevel.n2ImportantResult.priorityRank {
                newlyInsertedForBanner.append(item)
            }
        }

        if let st = latestState {
            reconcile(against: st)
        } else {
            persistItems()
        }

        guard masterEnabled && preferences.inAppBannersEnabled && !newlyInsertedForBanner.isEmpty else { return }

        let quiet = isCurrentlyQuietHours()
        let allowedNow = newlyInsertedForBanner.filter { item in
            if !quiet { return true }
            return item.level == .n4Critical && preferences.quietAllowCriticalN4
        }
        guard !allowedNow.isEmpty else { return }

        if soundEnabled && allowedNow.contains(where: { $0.level.priorityRank >= BridgeNotificationLevel.n3DecisionRequired.priorityRank }) {
            Haptics.notifyWarning()
        }

        // NOTIF-10A Anti-Storm Coalescing (> 3 simultaneous alert events on reconnect)
        if allowedNow.count > 3 {
            let highest = allowedNow.max(by: { $0.level.priorityRank < $1.level.priorityRank }) ?? allowedNow[0]
            enqueueBanner(
                NotificationBannerPayload(
                    id: "storm_\(highest.seqId)",
                    variant: .coalescedReconnect,
                    level: highest.level,
                    title: "Có \(allowedNow.count) thông báo mới khi kết nối lại",
                    body: "Chạm để mở Trung tâm Thông báo và xem chi tiết.",
                    targetPage: -1,
                    targetSlot: -1,
                    targetTaskId: "",
                    targetPlanUid: "",
                    notificationItemId: nil
                )
            )
        } else {
            for item in allowedNow {
                let variant: NotificationBannerVariant = {
                    switch item.level {
                    case .n4Critical: return .criticalAlert
                    case .n3DecisionRequired: return .decisionRequired
                    default: return .infoOrResult
                    }
                }()
                enqueueBanner(
                    NotificationBannerPayload(
                        id: item.id,
                        variant: variant,
                        level: item.level,
                        title: item.title,
                        body: item.body,
                        targetPage: item.targetPage,
                        targetSlot: item.targetSlot,
                        targetTaskId: item.targetTaskId,
                        targetPlanUid: item.targetPlanUid,
                        notificationItemId: item.id
                    )
                )
            }
        }
    }

    // MARK: - Reconcile Against Live Snapshot (`✓ Đã xử lý từ PC`)

    func reconcile(against state: MobileSyncStateDto) {
        var didChange = false
        var syncedResolvedBannerTitle: String? = nil

        let allPlans: [MobilePlanCardDto] = state.group_messages.compactMap { $0.plan_card }
            + (state.slots.first(where: { $0.slot_id == "codex" })?.messages.compactMap { $0.plan_card } ?? [])

        for idx in items.indices {
            guard items[idx].resolution == .pendingAction else { continue }

            // 1. Pending Plan Proposal reconciled when plan is now approved (has linked_task_id)
            if !items[idx].targetPlanUid.isEmpty,
               let matchedPlan = allPlans.first(where: { $0.plan_uid == items[idx].targetPlanUid }),
               !matchedPlan.linked_task_id.isEmpty {
                items[idx].resolution = .resolvedOnPC
                items[idx].resolvedNote = "Đã phê duyệt thành \(matchedPlan.linked_task_id)"
                didChange = true
                syncedResolvedBannerTitle = items[idx].title
                continue
            }

            // 2. Scope Expansion pending reconciled if scope_expansion on active workflow cleared
            if items[idx].category == .permissionScope && !items[idx].targetTaskId.isEmpty {
                if state.workflows.active_task_id == items[idx].targetTaskId {
                    let hasPendingScope = state.workflows.original_steps.contains {
                        $0.scope_expansion?.status == "pending"
                    }
                    let hasWriteBlocker = state.workflows.banner_kind == "write_permission"
                        || state.workflows.control_state == "awaiting_write_approval"
                    if !hasPendingScope && !hasWriteBlocker && state.workflows.attention_steps_count == 0 {
                        items[idx].resolution = .resolvedOnPC
                        items[idx].resolvedNote = "Quyền hoặc phạm vi đã được cập nhật"
                        didChange = true
                        syncedResolvedBannerTitle = items[idx].title
                    }
                }
            }

            // 3. Acceptance notification reconciled once user_accepted == true
            if items[idx].category == .acceptance && !items[idx].targetTaskId.isEmpty {
                if state.workflows.active_task_id == items[idx].targetTaskId && state.workflows.user_accepted {
                    items[idx].resolution = .resolvedOnPC
                    items[idx].resolvedNote = "Quy trình đã được nghiệm thu"
                    didChange = true
                }
            }
        }

        if didChange {
            persistItems()
            if let resolvedTitle = syncedResolvedBannerTitle, preferences.inAppBannersEnabled {
                enqueueBanner(
                    NotificationBannerPayload(
                        id: "pc_sync_\(UUID().uuidString)",
                        variant: .pcSyncedResolution,
                        level: .n1Info,
                        title: "Đã cập nhật trạng thái từ PC",
                        body: resolvedTitle,
                        targetPage: -1,
                        targetSlot: -1,
                        targetTaskId: "",
                        targetPlanUid: "",
                        notificationItemId: nil
                    )
                )
            }
        }
    }

    // MARK: - User Actions (`isRead` strictly separate from `resolution`!)

    func markRead(_ itemId: String) {
        if let idx = items.firstIndex(where: { $0.id == itemId }), !items[idx].isRead {
            items[idx].isRead = true
            persistItems()
        }
    }

    func markAllRead() {
        var changed = false
        for idx in items.indices where !items[idx].isRead {
            items[idx].isRead = true
            changed = true
        }
        if changed { persistItems() }
    }

    func markResolvedLocal(_ itemId: String, note: String = "Đã xử lý trên thiết bị này") {
        if let idx = items.firstIndex(where: { $0.id == itemId }) {
            items[idx].isRead = true
            if items[idx].resolution == .pendingAction {
                items[idx].resolution = .resolvedLocal
                items[idx].resolvedNote = note
            }
            persistItems()
        }
    }

    func markUnavailable(_ itemId: String) {
        if let idx = items.firstIndex(where: { $0.id == itemId }) {
            items[idx].isRead = true
            items[idx].resolution = .expiredOrUnavailable
            items[idx].resolvedNote = "Mục này không còn tồn tại trong trạng thái hiện tại."
            persistItems()
        }
    }

    func dismissActiveBanner() {
        bannerDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.16)) {
            activeBanner = nil
        }
        showNextQueuedBannerIfAny()
    }

    func resetPreferencesToDefault() {
        preferences = NotificationPreferences()
        persistPreferences()
    }

    func savePreferences() {
        persistPreferences()
    }

    // MARK: - Helpers & Persistence

    private func enqueueBanner(_ payload: NotificationBannerPayload) {
        if activeBanner == nil {
            presentBannerNow(payload)
        } else {
            bannerQueue.append(payload)
        }
    }

    private func presentBannerNow(_ payload: NotificationBannerPayload) {
        bannerDismissTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            activeBanner = payload
        }
        // N3 Decision & N4 Critical stay pinned longer until dismissed or tapped!
        if payload.variant == .decisionRequired || payload.variant == .criticalAlert {
            return
        }
        bannerDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_500_000_000)
            guard !Task.isCancelled else { return }
            self?.dismissActiveBanner()
        }
    }

    private func showNextQueuedBannerIfAny() {
        guard activeBanner == nil, !bannerQueue.isEmpty else { return }
        let next = bannerQueue.removeFirst()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            self?.presentBannerNow(next)
        }
    }

    private func upsertSemanticItem(_ item: BridgeNotificationItem) {
        if let idx = items.firstIndex(where: { $0.semanticKey == item.semanticKey && $0.resolution == .pendingAction }) {
            items[idx].title = item.title
            items[idx].body = item.body
            items[idx].seqId = item.seqId
            items[idx].createdAtMs = item.createdAtMs
            items[idx].isRead = false
        } else {
            items.insert(item, at: 0)
            if items.count > 200 {
                items = Array(items.prefix(200))
            }
        }
    }

    private func classify(
        title: String,
        body: String,
        tone: String,
        targetTaskId: String,
        targetPlanUid: String,
        allowSoundAndLockscreen: Bool
    ) -> (BridgeNotificationLevel, BridgeNotificationCategory, Bool) {
        let low = "\(title) \(body)".lowercased()
        if !targetPlanUid.isEmpty || low.contains("kế hoạch") {
            return (.n3DecisionRequired, .planProposal, true)
        }
        if low.contains("phạm vi") || low.contains("quyền ghi") || low.contains("phê duyệt") || low.contains("chờ bạn") {
            return (.n3DecisionRequired, .permissionScope, true)
        }
        if low.contains("nghiệm thu") {
            return (.n3DecisionRequired, .acceptance, true)
        }
        if tone.lowercased() == "red" || low.contains("nghiêm trọng") || low.contains("hết ngân sách") || low.contains("mất kết nối") {
            return (.n4Critical, .budgetAndSystem, false)
        }
        if low.contains("tự thử lại") || low.contains("chuyển bước") {
            return (.n0Internal, .workflowProgress, false)
        }
        if !targetTaskId.isEmpty {
            return (.n2ImportantResult, .workflowProgress, allowSoundAndLockscreen)
        }
        if allowSoundAndLockscreen {
            return (.n2ImportantResult, .agentReply, false)
        }
        return (.n1Info, .connectionHealth, false)
    }

    private func isCategoryEnabled(_ category: BridgeNotificationCategory) -> Bool {
        switch category {
        case .agentReply: return preferences.allowDirectReplies
        case .planProposal: return preferences.allowPlanProposals
        case .permissionScope: return preferences.allowPermissionsAndScope
        case .acceptance: return preferences.allowAcceptanceAndCompletion
        case .workflowProgress: return preferences.allowWorkflowProgress
        case .budgetAndSystem, .connectionHealth: return preferences.allowBudgetAndSystem
        }
    }

    private func semanticKeyFor(
        category: BridgeNotificationCategory,
        taskId: String,
        planUid: String,
        title: String,
        body: String
    ) -> String {
        if !planUid.isEmpty { return "plan:\(planUid)" }
        if category == .permissionScope && !taskId.isEmpty { return "scope:\(taskId)" }
        if category == .acceptance && !taskId.isEmpty { return "accept:\(taskId)" }
        if !taskId.isEmpty { return "task:\(taskId):\(title.prefix(32))" }
        return "msg:\(title.prefix(32)):\(body.prefix(24))"
    }

    private func loadFromDisk() {
        if let data = try? Data(contentsOf: itemsFileURL),
           let decoded = try? JSONDecoder().decode([BridgeNotificationItem].self, from: data) {
            self.items = decoded
        }
        if let data = try? Data(contentsOf: prefsFileURL),
           let decoded = try? JSONDecoder().decode(NotificationPreferences.self, from: data) {
            self.preferences = decoded
        }
    }

    private func persistItems() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: itemsFileURL, options: .atomic)
        }
    }

    private func persistPreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            try? data.write(to: prefsFileURL, options: .atomic)
        }
    }
}
