import AVKit
import SwiftUI
import UIKit

// MARK: - Phase 2: Streamlined Workflows Hub & Single-Box Step Timeline

struct WorkflowsView: View {
    struct ScopeReviewSheetItem: Identifiable, Equatable {
        let taskId: String
        let scope: MobileScopeExpansionDto
        var id: String { "\(taskId)::\(scope.approval_id)::\(scope.status)" }
    }

    struct InspectedTurnSelection: Identifiable, Equatable {
        let stepNumber: Int
        let stepTitle: String
        let stepTargetPaths: [String]
        let turn: MobileWorkflowTurnDto
        var id: String { "\(taskIdFallback)::\(turn.turn_id)" }
        private var taskIdFallback: String { turn.task_id }
    }

    enum WorkflowFilterChip: String, CaseIterable {
        case all = "Tất cả"
        case blocked = "Cần xử lý"
        case running = "Đang chạy"
        case done = "Đã xong"
    }

    @ObservedObject var store: MobileSyncStore
    @State private var searchQuery: String = ""
    @State private var selectedFilter: WorkflowFilterChip = .all
    @State private var navPath: [String] = []

    private var wf: MobileWorkflowsDto { store.state.workflows }

    private var sortedTasks: [MobileTaskSummaryDto] {
        wf.tasks.sorted { lhs, rhs in
            let lTime = lhs.created_at.isEmpty ? lhs.updated_at : lhs.created_at
            let rTime = rhs.created_at.isEmpty ? rhs.updated_at : rhs.created_at
            if lTime != rTime && !lTime.isEmpty && !rTime.isEmpty {
                return lTime > rTime
            }
            if lhs.task_id == wf.active_task_id { return true }
            if rhs.task_id == wf.active_task_id { return false }
            return lhs.task_id < rhs.task_id
        }
    }

    private var filteredTasks: [MobileTaskSummaryDto] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return sortedTasks.filter { task in
            let matchesFilter: Bool = {
                switch selectedFilter {
                case .all:
                    return true
                case .blocked:
                    let s = task.state.lowercased()
                    return s.contains("pause") || s.contains("block") || s.contains("wait") || !task.blocker_reason.isEmpty
                        || (task.task_id == wf.active_task_id && (wf.attention_steps_count > 0 || wf.reverify_steps_count > 0))
                case .running:
                    let s = task.state.lowercased()
                    let isMultiPartial = task.total_steps > 1 && task.completed_steps < task.total_steps
                    return s.contains("run") || s.contains("progress") || s.contains("ready")
                        || (isMultiPartial && !s.contains("cancel") && !s.contains("fail"))
                case .done:
                    if task.total_steps > 1 && task.completed_steps < task.total_steps {
                        return false
                    }
                    return task.user_accepted || task.state.lowercased().contains("complete") || task.state.lowercased().contains("accept")
                }
            }()
            guard matchesFilter else { return false }
            if q.isEmpty { return true }
            return task.task_id.lowercased().contains(q)
                || task.title.lowercased().contains(q)
                || task.objective.lowercased().contains(q)
                || task.target_paths.contains(where: { $0.lowercased().contains(q) })
        }
    }

    private func openWorkflow(_ taskId: String) {
        BridgeTheme.tapLight()
        store.viewedWorkflowId = taskId
        if navPath != [taskId] {
            navPath = [taskId]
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
                                Text("Quy trình")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                Text("Theo dõi từng bước rõ ràng, xử lý lỗi 1 chạm")
                                    .font(.system(size: 13))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            }
                            Spacer()
                            if wf.attention_steps_count > 0 || wf.reverify_steps_count > 0 {
                                StatusPill(
                                    text: "\(wf.attention_steps_count + wf.reverify_steps_count) cần xử lý",
                                    tone: "amber",
                                    showDot: true
                                )
                            }
                        }

                        BridgeSearchField(placeholder: "Tìm mã TASK, tiêu đề hoặc đường dẫn tệp...", text: $searchQuery)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(WorkflowFilterChip.allCases, id: \.self) { chip in
                                    let active = (selectedFilter == chip)
                                    Button {
                                        BridgeTheme.tapLight()
                                        selectedFilter = chip
                                    } label: {
                                        Text(chip.rawValue)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(active ? .white : BridgeTheme.textSecondary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .frame(minHeight: 34)
                                            .background(Capsule().fill(active ? BridgeTheme.primaryBlue : BridgeTheme.bgSurface))
                                            .overlay(Capsule().stroke(active ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if !wf.active_task_id.isEmpty && (wf.attention_steps_count > 0 || wf.reverify_steps_count > 0) {
                            let stepHint = wf.attention_step_number > 0 ? "Bước \(wf.attention_step_number)" : "Quy trình đang chờ"
                            Button {
                                openWorkflow(wf.active_task_id)
                            } label: {
                                BridgeCard(background: BridgeTheme.amberSoft, border: BridgeTheme.amberBorder) {
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.system(size: 17, weight: .semibold))
                                            .foregroundColor(BridgeTheme.amber)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("\(wf.active_task_id) · \(stepHint) cần bạn xử lý")
                                                .font(.system(size: 13.5, weight: .bold))
                                                .foregroundColor(BridgeTheme.textPrimary)
                                            Text(!wf.attention_callout.isEmpty ? wf.attention_callout : wf.banner_text)
                                                .font(.system(size: 12.5))
                                                .foregroundColor(BridgeTheme.textSecondary)
                                                .lineLimit(2)
                                        }
                                        Spacer(minLength: 4)
                                        Text("Mở ›")
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }

                        if store.endpoint == nil {
                            BridgeEmptyStateCard(
                                icon: "qrcode.viewfinder",
                                title: "Chưa kết nối với Bridge PC",
                                message: "Quét mã QR trên PC để đồng bộ danh sách quy trình và kiểm chứng.",
                                actionLabel: "Ghép nối ngay"
                            ) {
                                store.showPairingSheet = true
                            }
                        } else if filteredTasks.isEmpty {
                            let emptyTitle: String = {
                                if selectedFilter == .done { return "Chưa có quy trình đã hoàn tất" }
                                if !searchQuery.isEmpty { return "Không tìm thấy quy trình khớp" }
                                return "Chưa có quy trình đang mở"
                            }()
                            let emptyMsg: String = {
                                if selectedFilter == .done {
                                    return "Máy chủ hiện đồng bộ các quy trình đang hoạt động hoặc vừa chạy. Lập kế hoạch mới ở tab Tương tác."
                                }
                                return "Thử đổi bộ lọc hoặc lập kế hoạch trong Kênh Chung — Codex để tạo quy trình."
                            }()
                            BridgeEmptyStateCard(
                                icon: "tray",
                                title: emptyTitle,
                                message: emptyMsg,
                                actionLabel: (selectedFilter != .all || !searchQuery.isEmpty) ? "Xem tất cả" : nil
                            ) {
                                selectedFilter = .all
                                searchQuery = ""
                            }
                        } else {
                            VStack(spacing: 10) {
                                ForEach(filteredTasks) { task in
                                    WorkflowHubTaskCard(
                                        task: task,
                                        isActiveSelected: task.task_id == wf.active_task_id,
                                        activeWorkflow: task.task_id == wf.active_task_id ? wf : nil
                                    ) {
                                        openWorkflow(task.task_id)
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
            .navigationDestination(for: String.self) { taskId in
                WorkflowDetailTimelineView(store: store, taskId: taskId)
            }
        }
        .onChange(of: store.pendingFocusTaskSeq) { _ in
            let tid = store.pendingFocusTaskId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !tid.isEmpty {
                openWorkflow(tid)
            }
        }
    }
}

private struct WorkflowHubTaskCard: View {
    let task: MobileTaskSummaryDto
    let isActiveSelected: Bool
    let activeWorkflow: MobileWorkflowsDto?
    let onTap: () -> Void

    var body: some View {
        let total = max(activeWorkflow?.total_steps ?? task.total_steps, 1)
        let completed = min(activeWorkflow?.passed_steps_count ?? task.completed_steps, total)
        let allStepsDone = total > 0 && completed >= total
        let userAccepted = allStepsDone && (task.user_accepted || (activeWorkflow?.user_accepted ?? false))
        let wp = !task.state_tone.isEmpty
            ? BridgeTheme.toneColors(task.state_tone)
            : BridgeTheme.workStatusPalette(state: task.state, userAccepted: userAccepted)
        let progress = Double(completed) / Double(total)
        let attentionCount = activeWorkflow?.attention_steps_count ?? 0

        Button(action: onTap) {
            BridgeCard(
                background: BridgeTheme.bgSurface,
                border: isActiveSelected ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle
            ) {
                HStack(alignment: .top, spacing: 8) {
                    Text(!task.created_at_label.isEmpty ? "\(task.created_at_label) · \(task.task_id)" : task.task_id)
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(BridgeTheme.primaryBlue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(BridgeTheme.primaryBlueSoft))
                        .lineLimit(1)

                    Spacer()

                    Text(task.state_label.isEmpty ? "Đang theo dõi" : task.state_label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(wp.fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(wp.bg))
                        .overlay(Capsule().stroke(wp.border, lineWidth: 1))
                }

                Text(!task.display_title.isEmpty ? task.display_title : (task.title.isEmpty ? task.objective : task.title))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)

                if !task.blocker_reason.isEmpty && !userAccepted {
                    Text(task.blocker_reason)
                        .font(.system(size: 12))
                        .foregroundColor(BridgeTheme.amber)
                        .lineLimit(2)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Tiến độ: \(completed)/\(total) bước xong")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BridgeTheme.textSecondary)
                        Spacer()
                        if attentionCount > 0 {
                            Text("\(attentionCount) bước cần xử lý")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(BridgeTheme.amber)
                        }
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(BridgeTheme.bgSubtle)
                            Capsule()
                                .fill((userAccepted || completed == total) ? BridgeTheme.emerald : (attentionCount > 0 ? BridgeTheme.amber : BridgeTheme.primaryBlue))
                                .frame(width: max(6, geo.size.width * CGFloat(progress)))
                        }
                    }
                    .frame(height: 6)
                }

                HStack(spacing: 8) {
                    Label("\(task.target_paths.count) tệp mục tiêu", systemImage: "doc.text")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(BridgeTheme.textMuted)
                    Spacer()
                    Text("Xem các bước ›")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BridgeTheme.primaryBlue)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Streamlined Workflow Detail Vertical Timeline

struct WorkflowDetailTimelineView: View {
    @ObservedObject var store: MobileSyncStore
    let taskId: String
    @Environment(\.dismiss) private var dismiss

    @State private var selectedStepForFlowcard: MobileOriginalStepDto? = nil
    @State private var inspectedTurn: WorkflowsView.InspectedTurnSelection? = nil
    @State private var activeScopeSheetItem: WorkflowsView.ScopeReviewSheetItem? = nil
    @State private var manualScopeTargetStep: MobileOriginalStepDto? = nil
    @State private var permissionChecklistStep: MobileOriginalStepDto? = nil
    @State private var showPlanAdjustmentSheet: Bool = false
    @State private var planAdjustmentAnchorTaskId: String = ""
    @State private var showCancelConfirm: Bool = false
    @State private var previewAttachment: MobileStepAttachmentDto? = nil
    @State private var sharedTempFileItem: SharedTempFileItem? = nil
    @State private var downloadingAttachmentId: String = ""

    private var wf: MobileWorkflowsDto { store.state.workflows }
    private var isSyncedActiveTask: Bool {
        wf.active_task_id == taskId || wf.original_steps.contains(where: { $0.task_id == taskId })
    }

    private var taskSummary: MobileTaskSummaryDto? {
        wf.tasks.first(where: { $0.task_id == taskId })
    }

    var body: some View {
        let totalSteps = max(wf.total_steps, max(wf.original_steps.count, 1))
        let allDone = wf.passed_steps_count >= totalSteps
        let wp: (fg: Color, bg: Color, border: Color) = {
            if isSyncedActiveTask && !wf.active_task_state_tone.isEmpty {
                return BridgeTheme.toneColors(wf.active_task_state_tone)
            }
            if let tone = taskSummary?.state_tone, !tone.isEmpty {
                return BridgeTheme.toneColors(tone)
            }
            return BridgeTheme.workStatusPalette(
                state: isSyncedActiveTask ? wf.control_state : (taskSummary?.state ?? ""),
                userAccepted: allDone && (isSyncedActiveTask ? wf.user_accepted : (taskSummary?.user_accepted ?? false))
            )
        }()

        VStack(spacing: 0) {
            // Sub-header (< Quay lại + TASK ID + Single authoritative state badge)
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

                VStack(alignment: .leading, spacing: 2) {
                    let fullHeaderTitle: String = isSyncedActiveTask
                        ? (!wf.workflow_group_title.isEmpty ? wf.workflow_group_title : (!wf.active_task_title.isEmpty ? wf.active_task_title : (taskSummary?.title ?? "Chi tiết quy trình")))
                        : (taskSummary?.display_title.isEmpty == false ? (taskSummary?.display_title ?? "Chi tiết quy trình") : (taskSummary?.title ?? "Chi tiết quy trình"))
                    let createdSubtitle: String = {
                        if isSyncedActiveTask && !wf.created_at_full_label.isEmpty {
                            return "Tạo lúc \(wf.created_at_full_label) · \(taskId)"
                        }
                        if let lbl = taskSummary?.created_at_full_label, !lbl.isEmpty {
                            return "Tạo lúc \(lbl) · \(taskId)"
                        }
                        if let lbl = taskSummary?.created_at_label, !lbl.isEmpty {
                            return "\(lbl) · \(taskId)"
                        }
                        return taskId
                    }()
                    Text(fullHeaderTitle)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(createdSubtitle)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(BridgeTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(isSyncedActiveTask
                    ? (wf.active_task_state_label.isEmpty ? (taskSummary?.state_label ?? "Đang xử lý") : wf.active_task_state_label)
                    : (taskSummary?.state_label ?? "Chỉ đọc"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(wp.fg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(wp.bg))
                    .overlay(Capsule().stroke(wp.border, lineWidth: 1))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(BridgeTheme.bgSurface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(BridgeTheme.borderSubtle).frame(height: 1)
            }

            if !isSyncedActiveTask {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let summary = taskSummary {
                            BridgeCard(background: BridgeTheme.bgSurface) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(summary.title.isEmpty ? summary.task_id : summary.title)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(BridgeTheme.textPrimary)

                                    if !summary.objective.isEmpty {
                                        Text(summary.objective)
                                            .font(.system(size: 13))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                    }

                                    HStack(spacing: 12) {
                                        Label("\(summary.completed_steps)/\(summary.total_steps) bước", systemImage: "checklist")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(BridgeTheme.textPrimary)
                                        if !summary.updated_at.isEmpty {
                                            Text(summary.updated_at)
                                                .font(.system(size: 11))
                                                .foregroundColor(BridgeTheme.textMuted)
                                        }
                                    }

                                    BusyActionButton(
                                        title: "Mở làm quy trình hiện tại trên PC",
                                        icon: "arrow.right.circle.fill",
                                        style: .primaryBlue,
                                        isBusy: store.isActionBusy("sel_wf_\(summary.task_id)"),
                                        isEnabled: store.isConnectedToPc,
                                        fullWidth: true
                                    ) {
                                        store.dispatchCommand(
                                            busyKey: "sel_wf_\(summary.task_id)",
                                            action: "select_task",
                                            payload: ["task_id": .string(summary.task_id)]
                                        )
                                    }
                                }
                            }
                        } else {
                            BridgeEmptyStateCard(
                                icon: "doc.text.magnifyingglass",
                                title: "Không tìm thấy chi tiết cho \(taskId)",
                                message: "Kéo để làm mới dữ liệu từ Bridge PC."
                            )
                        }
                    }
                    .padding(14)
                }
                .background(BridgeTheme.bgCanvas)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if !store.isConnectedToPc {
                                BridgeCard(background: BridgeTheme.amberSoft, border: BridgeTheme.amberBorder) {
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: "wifi.slash")
                                            .foregroundColor(BridgeTheme.amber)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("Mất kết nối với Bridge PC")
                                                .font(.system(size: 12.5, weight: .bold))
                                                .foregroundColor(BridgeTheme.amber)
                                            Text("Đang chờ kết nối lại tự động. Các nút thao tác tạm khóa an toàn.")
                                                .font(.system(size: 11.5))
                                                .foregroundColor(BridgeTheme.textPrimary)
                                        }
                                    }
                                }
                            }

                            // 1. Clean Top Progress + Auto/Manual Bar (Zero banner / hunk clutter!)
                            topOverviewAndControlCard(proxy: proxy)

                            // 1b. Codex-Planned Final Workflow Acceptance & Real Carbon Verification Card
                            if let acc = wf.workflow_acceptance, acc.visible {
                                WorkflowAcceptanceCardView(store: store, acc: acc)
                            }

                            // 2. Clean Vertical Step Timeline — One Unified Box Per Step!
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Lộ trình các bước (\(wf.original_steps.count))")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)

                                ForEach(Array(wf.original_steps.enumerated()), id: \.element.id) { idx, step in
                                    WorkflowTimelineStepRow(
                                        store: store,
                                        wf: wf,
                                        step: step,
                                        isLast: idx == wf.original_steps.count - 1,
                                        downloadingAttachmentId: downloadingAttachmentId,
                                        onOpenFlowcardDetail: {
                                            selectedStepForFlowcard = step
                                        },
                                        onOpenScopeReview: { scope in
                                            activeScopeSheetItem = WorkflowsView.ScopeReviewSheetItem(taskId: step.task_id, scope: scope)
                                        },
                                        onOpenManualScope: {
                                            manualScopeTargetStep = step
                                        },
                                        onOpenPermissionChecklist: {
                                            permissionChecklistStep = step
                                        },
                                        onOpenPlanAdjustment: {
                                            planAdjustmentAnchorTaskId = step.task_id
                                            showPlanAdjustmentSheet = true
                                        },
                                        onSelectTurn: { turn in
                                            inspectedTurn = WorkflowsView.InspectedTurnSelection(
                                                stepNumber: step.step_number,
                                                stepTitle: step.title,
                                                stepTargetPaths: step.target_paths,
                                                turn: turn
                                            )
                                        },
                                        onPreviewAttachment: { att in
                                            previewAttachment = att
                                        },
                                        onShareAttachment: { att in
                                            downloadAndShareAttachment(att)
                                        }
                                    )
                                    .id("orig_step_\(step.task_id)")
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
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            let targetId = !store.pendingFocusTaskId.isEmpty ? store.pendingFocusTaskId : wf.attention_task_id
                            if !targetId.isEmpty {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    proxy.scrollTo("orig_step_\(targetId)", anchor: .center)
                                }
                                store.pendingFocusTaskId = ""
                            }
                        }
                    }
                }
            }
        }
        .background(BridgeTheme.bgCanvas)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $selectedStepForFlowcard) { step in
            FlowcardStepDetailSheet(
                store: store,
                step: step,
                onSelectTurn: { turn in
                    selectedStepForFlowcard = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        inspectedTurn = WorkflowsView.InspectedTurnSelection(
                            stepNumber: step.step_number,
                            stepTitle: step.title,
                            stepTargetPaths: step.target_paths,
                            turn: turn
                        )
                    }
                },
                onOpenScopeReview: { scope in
                    selectedStepForFlowcard = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        activeScopeSheetItem = WorkflowsView.ScopeReviewSheetItem(taskId: step.task_id, scope: scope)
                    }
                },
                onOpenPermissionChecklist: {
                    selectedStepForFlowcard = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        permissionChecklistStep = step
                    }
                }
            )
        }
        .sheet(item: $permissionChecklistStep) { step in
            PermissionChecklistSheetView(
                store: store,
                step: step,
                onOpenManualScope: {
                    permissionChecklistStep = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        manualScopeTargetStep = step
                    }
                }
            )
        }
        .sheet(isPresented: $showPlanAdjustmentSheet) {
            PlanAdjustmentSheetView(
                store: store,
                wf: wf,
                anchorTaskId: planAdjustmentAnchorTaskId
            )
        }
        .sheet(item: $inspectedTurn) { selection in
            TurnReportSheetView(store: store, initialSelection: selection)
        }
        .sheet(item: $activeScopeSheetItem) { item in
            ScopeExpansionReviewSheetView(
                store: store,
                item: item,
                onSwitchToWorkspacePicker: {
                    if let targetStep = wf.original_steps.first(where: { $0.task_id == item.taskId }) {
                        activeScopeSheetItem = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            manualScopeTargetStep = targetStep
                        }
                    }
                }
            )
        }
        .sheet(item: $manualScopeTargetStep) { step in
            ManualScopeRequestSheetView(store: store, step: step) {
                manualScopeTargetStep = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    if let refreshed = wf.original_steps.first(where: { $0.task_id == step.task_id }),
                       let se = refreshed.scope_expansion {
                        activeScopeSheetItem = WorkflowsView.ScopeReviewSheetItem(taskId: refreshed.task_id, scope: se)
                    }
                }
            }
        }
        .sheet(item: $previewAttachment) { att in
            StepAttachmentPreviewSheet(
                store: store,
                attachment: att,
                onShare: {
                    previewAttachment = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        downloadAndShareAttachment(att)
                    }
                }
            )
        }
        .sheet(item: $sharedTempFileItem) { item in
            AttachmentShareSheet(fileURL: item.url)
        }
        .alert("Dừng lượt đang chạy?", isPresented: $showCancelConfirm) {
            Button("Không", role: .cancel) {}
            Button("Dừng ngay", role: .destructive) {
                store.cancelLocalAndRemote(
                    busyKey: "wf_cancel",
                    remoteCancelAction: "cancel_orchestration"
                )
            }
        } message: {
            Text("Thao tác này dừng lượt đang chạy nhưng giữ nguyên toàn bộ các bước đã hoàn thành.")
        }
    }

    private func downloadAndShareAttachment(_ att: MobileStepAttachmentDto) {
        guard downloadingAttachmentId.isEmpty else { return }
        downloadingAttachmentId = att.id
        Task {
            defer { downloadingAttachmentId = "" }
            do {
                let localUrl = try await store.downloadStepAttachmentToTemp(att)
                sharedTempFileItem = SharedTempFileItem(url: localUrl)
            } catch {
                store.toastTone = "red"
                store.toastMessage = "Không thể tải tệp '\(att.file_name)' từ PC."
            }
        }
    }

    @ViewBuilder
    private func topOverviewAndControlCard(proxy: ScrollViewProxy) -> some View {
        let total = max(wf.total_steps, max(wf.original_steps.count, 1))
        let passed = min(wf.passed_steps_count, total)
        let ratio = Double(passed) / Double(total)
        let allDone = passed == total && wf.attention_steps_count == 0

        BridgeCard(background: BridgeTheme.bgSurface) {
            HStack {
                Text("Tiến độ: \(passed)/\(total) bước hoàn thành")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(["manual", "selected_task"], id: \.self) { modeKey in
                        let curMode = wf.execution_mode.lowercased()
                        let isSelected = modeKey == "selected_task"
                            ? ["selected_task", "bounded_auto", "auto"].contains(curMode)
                            : ["manual", "manual_task", "read_only", "review_only"].contains(curMode)
                        let label = modeKey == "selected_task" ? "Tự động" : "Thủ công"
                        Button {
                            BridgeTheme.tapLight()
                            if !isSelected {
                                store.dispatchCommand(
                                    busyKey: "wf_mode",
                                    action: "set_execution_mode",
                                    payload: ["mode": .string(modeKey)]
                                )
                            }
                        } label: {
                            Text(label)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(isSelected ? .white : BridgeTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(isSelected ? BridgeTheme.primaryBlue : Color.clear))
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isActionBusy("wf_mode") || !store.isConnectedToPc)
                    }
                }
                .padding(2)
                .background(Capsule().fill(BridgeTheme.bgSubtle))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(BridgeTheme.bgSubtle)
                    Capsule()
                        .fill(allDone ? BridgeTheme.emerald : (wf.attention_steps_count > 0 ? BridgeTheme.amber : BridgeTheme.primaryBlue))
                        .frame(width: max(6, geo.size.width * CGFloat(ratio)))
                }
            }
            .frame(height: 8)

            HStack(spacing: 8) {
                StatusPill(text: "\(passed) đã xong", tone: allDone ? "green" : "blue", showDot: false)
                if wf.attention_steps_count > 0 {
                    Button {
                        BridgeTheme.tapLight()
                        if !wf.attention_task_id.isEmpty {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo("orig_step_\(wf.attention_task_id)", anchor: .center)
                            }
                        }
                    } label: {
                        StatusPill(text: "\(wf.attention_steps_count) cần bạn xử lý ›", tone: "amber", showDot: true)
                    }
                    .buttonStyle(.plain)
                }
                if wf.pending_steps_count > 0 {
                    StatusPill(text: "\(wf.pending_steps_count) đang chờ", tone: "gray", showDot: false)
                }
                Spacer()
            }

            let isRunning = wf.control_state.lowercased().contains("run") || wf.action_busy
            let anyAdjustLoading = wf.original_steps.contains(where: { $0.plan_adjustment_status == "loading" })
            let canAdjustPlan = wf.original_steps.contains(where: { !$0.counts_as_passed })
            if wf.is_paused || isRunning || (wf.can_run_primary && wf.attention_steps_count == 0) {
                Divider().overlay(BridgeTheme.borderSubtle)
                HStack(spacing: 8) {
                    if wf.is_paused {
                        BusyActionButton(
                            title: "Tiếp tục chạy",
                            icon: "play.fill",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("wf_resume"),
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(busyKey: "wf_resume", action: "resume_orchestration")
                        }
                    } else if isRunning {
                        BusyActionButton(
                            title: "Tạm dừng",
                            icon: "pause.fill",
                            style: .amber,
                            isBusy: store.isActionBusy("wf_pause"),
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(busyKey: "wf_pause", action: "pause_orchestration")
                        }
                        BusyActionButton(
                            title: "Dừng hẳn",
                            icon: "stop.fill",
                            style: .danger,
                            isBusy: wf.is_cancelling || store.isActionBusy("wf_cancel"),
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            showCancelConfirm = true
                        }
                    } else if wf.can_run_primary {
                        BusyActionButton(
                            title: wf.run_button_label.isEmpty ? "Chạy bước tiếp theo" : wf.run_button_label,
                            icon: "play.fill",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("wf_run") || wf.action_busy,
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_run",
                                action: "run_primary_step",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }
                }
            }

            if canAdjustPlan {
                BusyActionButton(
                    title: "Điều chỉnh kế hoạch",
                    busyTitle: "Codex đang điều chỉnh...",
                    icon: "slider.horizontal.3",
                    style: .outline,
                    isBusy: anyAdjustLoading || store.isActionBusy("wf_adj_plan"),
                    isEnabled: store.isConnectedToPc,
                    fullWidth: true
                ) {
                    let targetTid = !wf.attention_task_id.isEmpty
                        ? wf.attention_task_id
                        : (wf.original_steps.first(where: { !$0.counts_as_passed })?.task_id ?? wf.active_task_id)
                    planAdjustmentAnchorTaskId = targetTid
                    showPlanAdjustmentSheet = true
                }
            }
        }
    }
}

// MARK: - Single-Box Vertical Timeline Step Row

private struct WorkflowTimelineStepRow: View {
    @ObservedObject var store: MobileSyncStore
    let wf: MobileWorkflowsDto
    let step: MobileOriginalStepDto
    let isLast: Bool
    let downloadingAttachmentId: String
    let onOpenFlowcardDetail: () -> Void
    let onOpenScopeReview: (MobileScopeExpansionDto) -> Void
    let onOpenManualScope: () -> Void
    let onOpenPermissionChecklist: () -> Void
    let onOpenPlanAdjustment: () -> Void
    let onSelectTurn: (MobileWorkflowTurnDto) -> Void
    let onPreviewAttachment: (MobileStepAttachmentDto) -> Void
    let onShareAttachment: (MobileStepAttachmentDto) -> Void

    @State private var showTurns: Bool = false

    private var dotPalette: (fg: Color, bg: Color, border: Color) {
        if step.counts_as_passed {
            return BridgeTheme.toneColors("green")
        }
        if step.needs_attention || !step.blocker_case.isEmpty {
            return BridgeTheme.toneColors("amber")
        }
        return BridgeTheme.toneColors(step.status_tone)
    }

    var body: some View {
        let p = dotPalette

        HStack(alignment: .top, spacing: 10) {
            // Vertical Timeline Spine
            VStack(spacing: 0) {
                Circle()
                    .fill(p.bg)
                    .frame(width: 28, height: 28)
                    .overlay(Circle().stroke(p.border, lineWidth: 1.5))
                    .overlay(
                        Group {
                            if step.counts_as_passed {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(p.fg)
                            } else if step.needs_attention || !step.blocker_case.isEmpty {
                                Image(systemName: "exclamationmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(p.fg)
                            } else {
                                Text("\(step.step_number)")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(p.fg)
                            }
                        }
                    )

                if !isLast {
                    Rectangle()
                        .fill(step.counts_as_passed ? BridgeTheme.emeraldBorder : BridgeTheme.borderSubtle)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 4)
                }
            }
            .frame(width: 28)

            // Single Unified Step Card
            BridgeCard(
                background: BridgeTheme.bgSurface,
                border: step.counts_as_passed
                    ? BridgeTheme.emeraldBorder
                    : ((step.needs_attention || !step.blocker_case.isEmpty) ? BridgeTheme.amberBorder : BridgeTheme.borderSubtle)
            ) {
                // 1. Header: Step Title + Single Status Pill
                Button(action: onOpenFlowcardDetail) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .top, spacing: 6) {
                            Text("Bước \(step.step_number): \(step.title)")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            WrappingStepStatusBadge(label: step.status_label, tone: step.status_tone)
                        }

                        if !step.latest_actor.isEmpty || !step.latest_time_label.isEmpty {
                            Text([step.latest_actor, step.latest_time_label].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.system(size: 11.5))
                                .foregroundColor(BridgeTheme.textMuted)
                        }
                    }
                }
                .buttonStyle(.plain)

                // 2. Single Authoritative Summary / Issue Box
                if step.counts_as_passed {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(BridgeTheme.emerald)
                        Text(step.objective.isEmpty ? "Bước này đã hoàn thành và được khóa xanh an toàn." : step.objective)
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .lineLimit(2)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.emeraldSoft))
                } else if step.blocker_case.isEmpty && !step.needs_attention && !step.needs_reverify && !step.needs_reassessment {
                    let readyToStart = step.can_start_step
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: readyToStart ? "play.circle.fill" : "clock")
                                .font(.system(size: 13))
                                .foregroundColor(readyToStart ? BridgeTheme.primaryBlue : BridgeTheme.textMuted)
                                .padding(.top, 1)
                            Text(!step.impact_summary.isEmpty
                                ? step.impact_summary
                                : (readyToStart
                                    ? "Các bước trước đã hoàn tất — sẵn sàng bắt đầu bước này."
                                    : "Đang chờ hoàn tất các bước trước."))
                                .font(.system(size: 12, weight: readyToStart ? .semibold : .regular))
                                .foregroundColor(readyToStart ? BridgeTheme.textPrimary : BridgeTheme.textSecondary)
                        }
                        if !step.objective.isEmpty {
                            Text(step.objective)
                                .font(.system(size: 11.5))
                                .foregroundColor(BridgeTheme.textSecondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(readyToStart ? BridgeTheme.primaryBlueSoft : BridgeTheme.bgSubtle))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(readyToStart ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle, lineWidth: 1)
                    )
                } else if !step.issue_headline.isEmpty || !step.impact_summary.isEmpty || !step.action_needed.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        if !step.issue_headline.isEmpty {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(BridgeTheme.amber)
                                    .padding(.top, 2)
                                Text(step.issue_headline)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                            }
                        }
                        if !step.impact_summary.isEmpty {
                            Text(step.impact_summary)
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textSecondary)
                        }
                        if let se = step.scope_expansion, !se.proposed_add_paths.isEmpty, step.blocker_case == "permission" {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Tệp xin cấp phép:")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                ForEach(se.proposed_add_paths.prefix(4), id: \.self) { p in
                                    Text("• \(p)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(BridgeTheme.primaryBlue)
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.amberSoft))
                } else if !step.objective.isEmpty {
                    Text(step.objective)
                        .font(.system(size: 12))
                        .foregroundColor(BridgeTheme.textSecondary)
                        .lineLimit(2)
                }

                // 3. Inline Codex Plain-Vietnamese Explanation (shown when user taps "Nhờ Codex giải thích")
                if !step.codex_explanation_vi.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                            Text("Giải thích từ Codex")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                        }
                        Text(step.codex_explanation_vi)
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textPrimary)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.primaryBlueSoft))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
                }

                // 3b. Lightweight Helium / Hydrogen Read-Only Step Analysis
                if let sa = step.step_analysis {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            if sa.status == "loading" {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: sa.status == "error" ? "exclamationmark.triangle.fill" : "wand.and.stars")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(sa.status == "error" ? BridgeTheme.dangerRed : BridgeTheme.primaryBlue)
                            }
                            Text("Phân tích bước · \(sa.agent_label.isEmpty ? "Helium/Hydrogen" : sa.agent_label)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(sa.status == "error" ? BridgeTheme.dangerRed : BridgeTheme.primaryBlue)
                            Spacer()
                            if !sa.updated_at_label.isEmpty {
                                Text(sa.updated_at_label)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(BridgeTheme.textMuted)
                            }
                        }
                        if sa.status == "loading" {
                            Text("Đang phân tích ngữ cảnh bước bằng tác nhân nhẹ (chỉ đọc)...")
                                .font(.system(size: 11.5))
                                .foregroundColor(BridgeTheme.textSecondary)
                        } else if !sa.analysis_vi.isEmpty {
                            Text(sa.analysis_vi)
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(sa.status == "error" ? BridgeTheme.dangerSoft : BridgeTheme.primaryBlueSoft))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(sa.status == "error" ? BridgeTheme.dangerBorder : BridgeTheme.primaryBlueBorder, lineWidth: 1))
                }

                // 4. Direct 1-Click Blocker Resolution OR Pending Step Start Button (Zero Chat Typing!)
                if !step.counts_as_passed && !step.blocker_case.isEmpty {
                    blockerActionDeck
                } else if !step.counts_as_passed && step.blocker_case.isEmpty && step.can_start_step {
                    BusyActionButton(
                        title: "Bắt đầu bước này",
                        busyTitle: "Đang khởi chạy...",
                        icon: "play.fill",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("sl_start_\(step.task_id)"),
                        isEnabled: store.isConnectedToPc && !wf.action_busy,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "sl_start_\(step.task_id)",
                            action: "streamlined_start_step",
                            payload: ["task_id": .string(step.task_id)]
                        )
                    }
                }

                // 5. Forward-Only Workflow Replan Card (Locks completed steps 1..k-1, rewrites k..M!)
                if let rp = step.forward_replan {
                    forwardReplanCard(rp: rp)
                }

                // 6. Real App Output & Carbon `npm run dev` Evidence Attachments (Images, WAV/MP3/MP4, Reports)
                if !step.attachments.isEmpty {
                    attachmentsCard
                }

                // 7. Codex Commit Suggestion + 1-Click Luna Selective Designated-File Commit
                if let cs = step.commit_suggestion {
                    commitSuggestionCard(cs: cs)
                }

                // 8. Clean Footer: Open Full Report, Lightweight Analysis & Collapsible Newest-First Turn History
                HStack(spacing: 10) {
                    Button(action: onOpenFlowcardDetail) {
                        Text("Báo cáo & tệp (\(step.target_paths.count)) ›")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                            .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)

                    let isAnalyzingStep = (step.step_analysis?.status == "loading") || store.isActionBusy("an_step_\(step.task_id)")
                    Button {
                        BridgeTheme.tapLight()
                        store.dispatchCommand(
                            busyKey: "an_step_\(step.task_id)",
                            action: "streamlined_analyze_step",
                            payload: ["task_id": .string(step.task_id)]
                        )
                    } label: {
                        HStack(spacing: 4) {
                            if isAnalyzingStep {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "wand.and.stars")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(isAnalyzingStep ? "Đang phân tích..." : "Phân tích bước")
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(BridgeTheme.primaryBlue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(BridgeTheme.primaryBlueSoft))
                    }
                    .buttonStyle(.plain)
                    .disabled(isAnalyzingStep || !store.isConnectedToPc)

                    Spacer()

                    if !step.turns.isEmpty {
                        Button {
                            BridgeTheme.tapLight()
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showTurns.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(showTurns ? "Ẩn lịch sử" : "Lịch sử (\(step.turns.count) lượt)")
                                Image(systemName: showTurns ? "chevron.up" : "chevron.down")
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .frame(minHeight: 32)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if showTurns {
                    VStack(spacing: 6) {
                        ForEach(Array(step.turns.reversed())) { turn in
                            Button {
                                BridgeTheme.tapLight()
                                onSelectTurn(turn)
                            } label: {
                                TurnHistoryRowCard(turn: turn)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var blockerActionDeck: some View {
        if step.blocker_case == "permission" {
            let perms = step.pending_permission_items
            VStack(alignment: .leading, spacing: 8) {
                if !perms.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Yêu cầu quyền đang chờ (\(perms.count)):")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        ForEach(perms.prefix(3)) { item in
                            Text("• \(item.title)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(BridgeTheme.primaryBlue)
                                .lineLimit(1)
                        }
                        if perms.count > 3 {
                            Text("+ \(perms.count - 3) mục khác")
                                .font(.system(size: 10.5))
                                .foregroundColor(BridgeTheme.textMuted)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSurface))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BridgeTheme.amberBorder, lineWidth: 1))

                    BusyActionButton(
                        title: "Xem yêu cầu & Xử lý quyền (\(perms.count))",
                        icon: "checklist.checked",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("sl_approve_\(step.task_id)"),
                        isEnabled: store.isConnectedToPc,
                        fullWidth: true
                    ) {
                        onOpenPermissionChecklist()
                    }
                } else {
                    BusyActionButton(
                        title: "Phê duyệt & Chạy tiếp",
                        icon: "checkmark.shield.fill",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("sl_approve_\(step.task_id)"),
                        isEnabled: store.isConnectedToPc && !wf.action_busy,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "sl_approve_\(step.task_id)",
                            action: "streamlined_approve_continue",
                            payload: ["task_id": .string(step.task_id)]
                        )
                    }

                    BusyActionButton(
                        title: "Từ chối",
                        icon: "xmark.circle.fill",
                        style: .danger,
                        isBusy: store.isActionBusy("sl_reject_\(step.task_id)"),
                        isEnabled: store.isConnectedToPc,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "sl_reject_\(step.task_id)",
                            action: "streamlined_decide_permission_items",
                            payload: [
                                "task_id": .string(step.task_id),
                                "approve": .bool(false)
                            ]
                        )
                    }
                }

                BusyActionButton(
                    title: "Nhờ Codex giải thích",
                    icon: "sparkles",
                    style: .outline,
                    isBusy: store.isActionBusy("sl_explain_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_explain_\(step.task_id)",
                        action: "streamlined_explain",
                        payload: ["task_id": .string(step.task_id)]
                    )
                }
            }
        } else if step.blocker_case == "permission_rejected" {
            VStack(alignment: .leading, spacing: 8) {
                if !step.rejected_permission_summary.isEmpty {
                    Text("Đã từ chối quyền: \(step.rejected_permission_summary)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(BridgeTheme.amber)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.amberSoft))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(BridgeTheme.amberBorder, lineWidth: 1))
                }

                BusyActionButton(
                    title: "Bỏ qua bước này & Chạy bước tiếp theo",
                    icon: "forward.fill",
                    style: .primaryBlue,
                    isBusy: store.isActionBusy("sl_force_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc && !wf.action_busy,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_force_\(step.task_id)",
                        action: "streamlined_force_pass",
                        payload: ["task_id": .string(step.task_id)]
                    )
                }

                HStack(spacing: 8) {
                    BusyActionButton(
                        title: "Điều chỉnh kế hoạch",
                        icon: "slider.horizontal.3",
                        style: .outline,
                        isBusy: step.plan_adjustment_status == "loading",
                        isEnabled: store.isConnectedToPc,
                        fullWidth: true
                    ) {
                        onOpenPlanAdjustment()
                    }

                    BusyActionButton(
                        title: "Chạy lại phạm vi cũ",
                        icon: "arrow.clockwise",
                        style: .amber,
                        isBusy: store.isActionBusy("sl_retry_norej_\(step.task_id)"),
                        isEnabled: store.isConnectedToPc && !wf.action_busy,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "sl_retry_norej_\(step.task_id)",
                            action: "streamlined_retry_without_rejected",
                            payload: ["task_id": .string(step.task_id)]
                        )
                    }
                }
            }
        } else if step.blocker_case == "verification_failed" {
            VStack(spacing: 8) {
                BusyActionButton(
                    title: "Nhờ Codex đổi hướng & Chạy lại",
                    icon: "sparkles",
                    style: .primaryBlue,
                    isBusy: store.isActionBusy("sl_change_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc && !wf.action_busy,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_change_\(step.task_id)",
                        action: "streamlined_change_approach",
                        payload: ["task_id": .string(step.task_id)]
                    )
                }

                BusyActionButton(
                    title: "Chốt đạt bước này & Qua bước tiếp",
                    icon: "checkmark.circle.fill",
                    style: .emerald,
                    isBusy: store.isActionBusy("sl_force_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc && !wf.action_busy,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_force_\(step.task_id)",
                        action: "streamlined_force_pass",
                        payload: ["task_id": .string(step.task_id)]
                    )
                }

                HStack(spacing: 8) {
                    BusyActionButton(
                        title: "Điều chỉnh kế hoạch",
                        icon: "slider.horizontal.3",
                        style: .outline,
                        isBusy: step.plan_adjustment_status == "loading",
                        isEnabled: store.isConnectedToPc,
                        fullWidth: true
                    ) {
                        onOpenPlanAdjustment()
                    }

                    BusyActionButton(
                        title: "Tạm dừng",
                        icon: "pause.fill",
                        style: .amber,
                        isBusy: store.isActionBusy("sl_pause_\(step.task_id)"),
                        isEnabled: store.isConnectedToPc,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "sl_pause_\(step.task_id)",
                            action: "streamlined_pause",
                            payload: ["task_id": .string(step.task_id)]
                        )
                    }
                }
            }
        } else if step.blocker_case == "disconnected" {
            HStack(spacing: 8) {
                BusyActionButton(
                    title: "Tự kết nối lại & Chạy tiếp",
                    icon: "bolt.horizontal.circle.fill",
                    style: .primaryBlue,
                    isBusy: store.isActionBusy("sl_reconn_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_reconn_\(step.task_id)",
                        action: "streamlined_reconnect_continue",
                        payload: ["task_id": .string(step.task_id)]
                    )
                }

                BusyActionButton(
                    title: "Tạm dừng",
                    icon: "pause.fill",
                    style: .amber,
                    isBusy: store.isActionBusy("sl_pause_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_pause_\(step.task_id)",
                        action: "streamlined_pause",
                        payload: ["task_id": .string(step.task_id)]
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func forwardReplanCard(rp: MobileForwardReplanDto) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(BridgeTheme.primaryBlue)
                Text("Đề xuất điều chỉnh kế hoạch từ Bước \(rp.from_step_number) (\(rp.old_total_steps) → \(rp.new_total_steps) bước)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(BridgeTheme.primaryBlue)
            }

            if !rp.locked_completed_steps.isEmpty {
                Text("Giữ nguyên \(rp.locked_completed_steps.count) bước đã hoàn thành: \(rp.locked_completed_steps.joined(separator: ", "))")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(BridgeTheme.emerald)
            }

            if !rp.reason_vi.isEmpty {
                Text(rp.reason_vi)
                    .font(.system(size: 11.5))
                    .foregroundColor(BridgeTheme.textSecondary)
            }

            ForEach(rp.proposed_tail_steps) { ts in
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bước \(ts.step_number): \(ts.title)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                    if !ts.objective.isEmpty {
                        Text(ts.objective)
                            .font(.system(size: 11))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .lineLimit(2)
                    }
                }
                .padding(7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 7).fill(BridgeTheme.bgSurface))
            }

            HStack(spacing: 8) {
                BusyActionButton(
                    title: "Áp dụng vào quy trình này",
                    icon: "checkmark.circle.fill",
                    style: .primaryBlue,
                    isBusy: store.isActionBusy("sl_app_rp_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_app_rp_\(step.task_id)",
                        action: "streamlined_apply_replan",
                        payload: [
                            "task_id": .string(step.task_id),
                            "auto_start": .bool(false)
                        ]
                    )
                }

                BusyActionButton(
                    title: "Hủy",
                    style: .outline,
                    isBusy: store.isActionBusy("sl_dis_rp_\(step.task_id)"),
                    isEnabled: store.isConnectedToPc
                ) {
                    store.dispatchCommand(
                        busyKey: "sl_dis_rp_\(step.task_id)",
                        action: "streamlined_dismiss_replan",
                        payload: ["task_id": .string(step.task_id)]
                    )
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.primaryBlueSoft))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
    }

    @ViewBuilder
    private var attachmentsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "paperclip.circle.fill")
                    .font(.system(size: 13.5))
                    .foregroundColor(BridgeTheme.primaryBlue)
                Text("Kết quả chạy thử & Tệp từ Carbon (\(step.attachments.count))")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                Spacer()
            }

            ForEach(step.attachments) { att in
                VStack(alignment: .leading, spacing: 6) {
                    if att.media_kind == "image" {
                        Button {
                            BridgeTheme.tapLight()
                            onPreviewAttachment(att)
                        } label: {
                            AuthenticatedStepImageView(
                                store: store,
                                attachment: att,
                                maxHeight: 190
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        Image(systemName: iconForMediaKind(att.media_kind))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(BridgeTheme.primaryBlue)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(att.file_name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .lineLimit(1)
                            if !att.size_label.isEmpty {
                                Text(att.size_label)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(BridgeTheme.textMuted)
                            }
                        }

                        Spacer(minLength: 4)

                        if att.media_kind == "audio" || att.media_kind == "video" || att.media_kind == "image" {
                            Button {
                                BridgeTheme.tapLight()
                                onPreviewAttachment(att)
                            } label: {
                                Text(att.media_kind == "audio" ? "Nghe" : (att.media_kind == "video" ? "Phát" : "Xem"))
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(BridgeTheme.primaryBlue))
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            BridgeTheme.tapLight()
                            onShareAttachment(att)
                        } label: {
                            if downloadingAttachmentId == att.id {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(BridgeTheme.primaryBlue)
                                    .padding(6)
                                    .background(Circle().fill(BridgeTheme.primaryBlueSoft))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSubtle))
            }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.bgSurface))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
    }

    private func iconForMediaKind(_ kind: String) -> String {
        switch kind {
        case "image": return "photo.fill"
        case "audio": return "waveform.circle.fill"
        case "video": return "play.rectangle.fill"
        default: return "doc.fill"
        }
    }

    @ViewBuilder
    private func commitSuggestionCard(cs: MobileCommitSuggestionDto) -> some View {
        if !cs.committed_hash.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(BridgeTheme.emerald)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Luna đã lưu commit cục bộ · SHA \(cs.committed_hash)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BridgeTheme.emerald)
                    Text("Chỉ commit đúng tệp chỉ định, không tự push lên remote.")
                        .font(.system(size: 11))
                        .foregroundColor(BridgeTheme.textSecondary)
                }
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.emeraldSoft))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(BridgeTheme.emeraldBorder, lineWidth: 1))
        } else {
            let hasErr = !cs.commit_error.isEmpty
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: hasErr ? "exclamationmark.octagon.fill" : "arrow.down.doc.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(hasErr ? BridgeTheme.dangerRed : BridgeTheme.primaryBlue)
                    Text(cs.scope_label.isEmpty ? "Gợi ý lưu code từ Codex" : cs.scope_label)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(hasErr ? BridgeTheme.dangerRed : BridgeTheme.primaryBlue)
                    Spacer()
                }

                // Persistent Detailed Commit Error Box (Never vanishes after 3s!)
                if hasErr {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Chi tiết lỗi khi thực hiện Commit:")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(BridgeTheme.dangerRed)
                            Spacer()
                            Button {
                                BridgeTheme.tapLight()
                                UIPasteboard.general.string = cs.commit_error
                                store.toastTone = "blue"
                                store.toastMessage = "Đã sao chép chi tiết lỗi commit."
                            } label: {
                                Text("Chép lỗi")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(BridgeTheme.primaryBlue)
                            }
                            .buttonStyle(.plain)
                        }
                        Text(cs.commit_error)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(BridgeTheme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSurface))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BridgeTheme.dangerBorder, lineWidth: 1))
                }

                // 1-Click Build/Cache `.gitignore` Hygiene Card
                if !cs.suggested_ignore_rules.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Đã tự loại trừ \(max(cs.excluded_junk_count, 1)) tệp rác build/cache khỏi commit (\(cs.suggested_ignore_rules.joined(separator: ", "))).")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(BridgeTheme.textPrimary)

                        BusyActionButton(
                            title: "Đưa rác build/cache vào .gitignore",
                            icon: "eye.slash.fill",
                            style: .amber,
                            isBusy: store.isActionBusy("sl_ignore_\(step.task_id)"),
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "sl_ignore_\(step.task_id)",
                                action: "streamlined_apply_gitignore",
                                payload: ["task_id": .string(step.task_id)]
                            )
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.amberSoft))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BridgeTheme.amberBorder, lineWidth: 1))
                }

                if !cs.designated_files.isEmpty {
                    Text(cs.commit_message)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(BridgeTheme.textPrimary)
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 7).fill(BridgeTheme.bgSurface))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Tệp chỉ định (\(cs.designated_files.count)) — chỉ commit cục bộ, không push:")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(BridgeTheme.textSecondary)
                        ForEach(cs.designated_files.prefix(6), id: \.self) { f in
                            let isStaged = cs.already_staged_files.contains(f)
                            let isDeleted = cs.deleted_files.contains(f)
                            let suffix = isDeleted
                                ? " (xóa tệp · đã lưu .bridge/trash)"
                                : (isStaged ? " (đã sẵn trong staged)" : "")
                            Text("• \(f)\(suffix)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(
                                    isDeleted
                                        ? BridgeTheme.amber
                                        : (isStaged ? BridgeTheme.emerald : BridgeTheme.textPrimary)
                                )
                        }
                        if cs.designated_files.count > 6 {
                            Text("+ \(cs.designated_files.count - 6) tệp chỉ định khác")
                                .font(.system(size: 10.5))
                                .foregroundColor(BridgeTheme.textMuted)
                        }
                    }
                }

                HStack(spacing: 8) {
                    if !cs.designated_files.isEmpty {
                        BusyActionButton(
                            title: hasErr ? "Thử lại Commit (Luna)" : "Lưu code (Luna Commit)",
                            icon: "checkmark.circle.fill",
                            style: .emerald,
                            isBusy: store.isActionBusy("sl_commit_\(step.task_id)"),
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "sl_commit_\(step.task_id)",
                                action: "streamlined_luna_commit",
                                payload: [
                                    "task_id": .string(step.task_id),
                                    "commit_message": .string(cs.commit_message)
                                ]
                            )
                        }
                    }

                    BusyActionButton(
                        title: hasErr ? "Đóng lỗi" : "Để sau",
                        style: .outline,
                        isBusy: store.isActionBusy("sl_dis_commit_\(step.task_id)"),
                        isEnabled: store.isConnectedToPc
                    ) {
                        store.dispatchCommand(
                            busyKey: "sl_dis_commit_\(step.task_id)",
                            action: "streamlined_dismiss_commit",
                            payload: ["task_id": .string(step.task_id)]
                        )
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(hasErr ? BridgeTheme.dangerSoft : BridgeTheme.primaryBlueSoft))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(hasErr ? BridgeTheme.dangerBorder : BridgeTheme.primaryBlueBorder, lineWidth: 1))
        }
    }
}

// MARK: - Media / Image / File Preview & Share Sheets for Carbon App Outputs

private struct SharedTempFileItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct AttachmentShareSheet: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct AuthenticatedStepImageView: View {
    @ObservedObject var store: MobileSyncStore
    let attachment: MobileStepAttachmentDto
    var maxHeight: CGFloat? = nil
    @State private var uiImage: UIImage? = nil
    @State private var didFail: Bool = false

    var body: some View {
        Group {
            if let uiImage {
                if let maxHeight {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: maxHeight)
                        .frame(maxWidth: .infinity)
                } else {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                }
            } else if didFail {
                HStack(spacing: 6) {
                    Image(systemName: "photo")
                    Text("Không thể tải ảnh \(attachment.file_name)")
                        .font(.system(size: 12))
                }
                .foregroundColor(BridgeTheme.primaryBlue)
                .padding(10)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Đang tải ảnh kết quả...")
                        .font(.system(size: 11.5))
                        .foregroundColor(BridgeTheme.textMuted)
                }
                .padding(10)
            }
        }
        .task(id: attachment.download_url) {
            didFail = false
            uiImage = nil
            if let loaded = await store.loadAuthenticatedAttachmentImage(attachment) {
                uiImage = loaded
            } else {
                didFail = true
            }
        }
    }
}

private struct StepAttachmentPreviewSheet: View {
    @ObservedObject var store: MobileSyncStore
    let attachment: MobileStepAttachmentDto
    let onShare: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer? = nil
    @State private var mediaError: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if store.stepAttachmentURL(attachment) != nil {
                    if attachment.media_kind == "image" {
                        ScrollView([.horizontal, .vertical]) {
                            AuthenticatedStepImageView(
                                store: store,
                                attachment: attachment
                            )
                            .padding(12)
                        }
                    } else if attachment.media_kind == "audio" || attachment.media_kind == "video" {
                        VStack(spacing: 12) {
                            if let player {
                                VideoPlayer(player: player)
                                    .frame(maxWidth: .infinity, minHeight: attachment.media_kind == "audio" ? 180 : 320)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .padding(.horizontal, 14)
                            } else if !mediaError.isEmpty {
                                Text(mediaError)
                                    .font(.system(size: 13))
                                    .foregroundColor(BridgeTheme.dangerRed)
                                    .multilineTextAlignment(.center)
                                    .padding(24)
                            } else {
                                ProgressView("Đang tải tệp phát an toàn...")
                                    .padding(24)
                            }
                            Text("\(attachment.file_name) · \(attachment.size_label)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(BridgeTheme.textSecondary)
                        }
                        .task(id: attachment.download_url) {
                            mediaError = ""
                            do {
                                let localURL = try await store.downloadStepAttachmentToTemp(attachment)
                                let av = AVPlayer(url: localURL)
                                self.player = av
                                av.play()
                            } catch {
                                mediaError = "Không tải được tệp media: \(error.localizedDescription)"
                            }
                        }
                        .onDisappear {
                            player?.pause()
                            player = nil
                        }
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "doc.richtext.fill")
                                .font(.system(size: 42))
                                .foregroundColor(BridgeTheme.primaryBlue)
                            Text(attachment.file_name)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                            Text(attachment.size_label)
                                .font(.system(size: 12.5))
                                .foregroundColor(BridgeTheme.textMuted)
                        }
                        .padding(24)
                    }
                } else {
                    Text("Chưa có kết nối tới Bridge PC để mở tệp này.")
                        .font(.system(size: 13))
                        .foregroundColor(BridgeTheme.textSecondary)
                        .padding(24)
                }

                Spacer()

                Button {
                    BridgeTheme.tapLight()
                    onShare()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text("Tải về / Chia sẻ tệp trên iPhone")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(RoundedRectangle(cornerRadius: 12).fill(BridgeTheme.primaryBlue))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle(attachment.file_name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Flowcard Step Detail Sheet (Read-Only Question + Full Report + Target Files + Newest-First History)

struct FlowcardStepDetailSheet: View {
    @ObservedObject var store: MobileSyncStore
    let step: MobileOriginalStepDto
    let onSelectTurn: (MobileWorkflowTurnDto) -> Void
    let onOpenScopeReview: (MobileScopeExpansionDto) -> Void
    var onOpenPermissionChecklist: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var questionText: String = ""

    private var wf: MobileWorkflowsDto { store.state.workflows }
    private var curStep: MobileOriginalStepDto {
        wf.original_steps.first(where: { $0.task_id == step.task_id }) ?? step
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        HStack {
                            Text("Bước \(curStep.step_number)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                            Spacer()
                            WrappingStepStatusBadge(label: curStep.status_label, tone: curStep.status_tone)
                        }
                        Text(curStep.full_title.isEmpty ? curStep.title : curStep.full_title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        if !curStep.objective.isEmpty {
                            Text(curStep.objective)
                                .font(.system(size: 13.5))
                                .foregroundColor(BridgeTheme.textSecondary)
                        }
                    }

                    if !curStep.counts_as_passed && curStep.blocker_case.isEmpty && curStep.can_start_step {
                        BusyActionButton(
                            title: "Bắt đầu bước này",
                            busyTitle: "Đang khởi chạy...",
                            icon: "play.fill",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("sl_start_\(curStep.task_id)"),
                            isEnabled: store.isConnectedToPc && !wf.action_busy,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "sl_start_\(curStep.task_id)",
                                action: "streamlined_start_step",
                                payload: ["task_id": .string(curStep.task_id)],
                                onResponse: { resp in
                                    if resp.ok {
                                        dismiss()
                                    }
                                }
                            )
                        }
                    }

                    // Read-Only Ask Codex About This Step
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        Text("Hỏi Codex về bước này (chỉ đọc)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        HStack(spacing: 8) {
                            TextField("Hỏi nhanh nguyên nhân, kết quả...", text: $questionText)
                                .font(.system(size: 13))
                                .textFieldStyle(.roundedBorder)
                            Button("Hỏi") {
                                let q = questionText.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !q.isEmpty else { return }
                                questionText = ""
                                store.dispatchCommand(
                                    busyKey: "v31_ask_\(curStep.task_id)",
                                    action: "v31_ask_codex_step",
                                    payload: [
                                        "workflow_id": .string(curStep.task_id),
                                        "step_id": .string(curStep.task_id),
                                        "question": .string(q)
                                    ]
                                )
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                        }
                        if let ans = wf.v31_flowcard_answer,
                           !ans.text.isEmpty,
                           (ans.workflow_id.isEmpty || ans.workflow_id == curStep.task_id || ans.step_id == curStep.task_id) {
                            Text(ans.text)
                                .font(.system(size: 12.5))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSubtle))
                        }
                    }

                    if !curStep.pending_permission_items.isEmpty, let onOpenPermissionChecklist {
                        Button {
                            onOpenPermissionChecklist()
                        } label: {
                            Text("Xem yêu cầu & Xử lý quyền (\(curStep.pending_permission_items.count)) ›")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(RoundedRectangle(cornerRadius: 11).fill(BridgeTheme.primaryBlue))
                        }
                        .buttonStyle(.plain)
                    } else if let se = curStep.scope_expansion, se.status == "pending" {
                        Button {
                            onOpenScopeReview(se)
                        } label: {
                            Text("Xem và duyệt mở rộng phạm vi ›")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(RoundedRectangle(cornerRadius: 11).fill(BridgeTheme.primaryBlue))
                        }
                        .buttonStyle(.plain)
                    }

                    BridgeCard(background: BridgeTheme.bgSurface) {
                        Text("Tệp mục tiêu (\(curStep.target_paths.count))")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        if curStep.target_paths.isEmpty {
                            Text("Chưa giới hạn tệp mục tiêu.")
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textMuted)
                        } else {
                            ForEach(curStep.target_paths, id: \.self) { path in
                                Text(path)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSubtle))
                            }
                        }
                    }

                    BridgeCard(background: BridgeTheme.bgSurface) {
                        Text("Lịch sử các lượt chạy (mới nhất ở trên · \(curStep.turns.count))")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        if curStep.turns.isEmpty {
                            Text("Bước này chưa có lượt chạy nào.")
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textMuted)
                        } else {
                            ForEach(Array(curStep.turns.reversed())) { turn in
                                Button {
                                    onSelectTurn(turn)
                                } label: {
                                    TurnHistoryRowCard(turn: turn)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Chi tiết Bước \(curStep.step_number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Unified Permission Checklist Sheet & In-Place Plan Adjustment Sheet

private struct PermissionChecklistSheetView: View {
    @ObservedObject var store: MobileSyncStore
    let step: MobileOriginalStepDto
    let onOpenManualScope: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedIds: Set<String> = []

    private var liveStep: MobileOriginalStepDto {
        store.state.workflows.original_steps.first(where: { $0.task_id == step.task_id }) ?? step
    }

    var body: some View {
        let items = liveStep.pending_permission_items
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    BridgeCard(background: BridgeTheme.amberSoft, border: BridgeTheme.amberBorder) {
                        Text("Bước \(liveStep.step_number): \(liveStep.title)")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        Text("Chọn chính xác từng quyền/tệp bạn đồng ý cấp phép cho lượt này. Nếu bấm Từ chối, quy trình sẽ KHÔNG tự chạy tiếp mà hiển thị 3 lựa chọn xử lý rõ ràng.")
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !liveStep.codex_explanation_vi.isEmpty {
                        BridgeCard(background: BridgeTheme.primaryBlueSoft, border: BridgeTheme.primaryBlueBorder) {
                            Text("Giải thích từ Codex")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                            Text(liveStep.codex_explanation_vi)
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textPrimary)
                        }
                    }

                    ForEach(items) { item in
                        let checked = selectedIds.contains(item.item_id)
                        Button {
                            BridgeTheme.tapLight()
                            if checked {
                                selectedIds.remove(item.item_id)
                            } else {
                                selectedIds.insert(item.item_id)
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: checked ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 19))
                                    .foregroundColor(checked ? BridgeTheme.primaryBlue : BridgeTheme.textMuted)
                                    .padding(.top, 1)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(kindLabel(item.kind))
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(BridgeTheme.primaryBlueSoft))
                                        if !item.actor_label.isEmpty {
                                            Text(item.actor_label)
                                                .font(.system(size: 10.5))
                                                .foregroundColor(BridgeTheme.textMuted)
                                        }
                                    }
                                    Text(item.title)
                                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if !item.reason_vi.isEmpty {
                                        Text(item.reason_vi)
                                            .font(.system(size: 11.5))
                                            .foregroundColor(BridgeTheme.textSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(11)
                            .background(RoundedRectangle(cornerRadius: 11).fill(BridgeTheme.bgSurface))
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(checked ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    BusyActionButton(
                        title: "Phê duyệt mục đã chọn & Tiếp tục",
                        icon: "checkmark.shield.fill",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("perm_app_\(liveStep.task_id)"),
                        isEnabled: store.isConnectedToPc && !selectedIds.isEmpty,
                        fullWidth: true
                    ) {
                        var paths: [String] = []
                        var cmds: [String] = []
                        for item in items where selectedIds.contains(item.item_id) {
                            if item.kind == "command" {
                                cmds.append(item.title)
                            } else {
                                paths.append(item.title)
                            }
                        }
                        store.dispatchCommand(
                            busyKey: "perm_app_\(liveStep.task_id)",
                            action: "streamlined_decide_permission_items",
                            payload: [
                                "task_id": .string(liveStep.task_id),
                                "approve": .bool(true),
                                "selected_paths": .array(paths.map { .string($0) }),
                                "selected_commands": .array(cmds.map { .string($0) })
                            ],
                            onResponse: { resp in
                                if resp.ok { dismiss() }
                            }
                        )
                    }

                    BusyActionButton(
                        title: "Từ chối",
                        icon: "xmark.circle.fill",
                        style: .danger,
                        isBusy: store.isActionBusy("perm_rej_\(liveStep.task_id)"),
                        isEnabled: store.isConnectedToPc,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "perm_rej_\(liveStep.task_id)",
                            action: "streamlined_decide_permission_items",
                            payload: [
                                "task_id": .string(liveStep.task_id),
                                "approve": .bool(false)
                            ],
                            onResponse: { resp in
                                if resp.ok { dismiss() }
                            }
                        )
                    }

                    HStack {
                        BusyActionButton(
                            title: "Nhờ Codex giải thích",
                            icon: "sparkles",
                            style: .outline,
                            isBusy: store.isActionBusy("sl_explain_\(liveStep.task_id)"),
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "sl_explain_\(liveStep.task_id)",
                                action: "streamlined_explain",
                                payload: ["task_id": .string(liveStep.task_id)]
                            )
                        }
                    }

                    Button(action: onOpenManualScope) {
                        Text("+ Chọn thêm tệp khác trong dự án")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Xử lý yêu cầu quyền")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                selectedIds = Set(items.filter { $0.selected_by_default }.map { $0.item_id })
                if selectedIds.isEmpty && !items.isEmpty {
                    selectedIds = Set(items.map { $0.item_id })
                }
            }
        }
    }

    private func kindLabel(_ kind: String) -> String {
        switch kind {
        case "command": return "Lệnh"
        case "delete_file": return "Xóa tệp"
        case "gui_or_tool": return "GUI / Công cụ"
        default: return "Tệp phạm vi"
        }
    }
}

private struct PlanAdjustmentSheetView: View {
    @ObservedObject var store: MobileSyncStore
    let wf: MobileWorkflowsDto
    let anchorTaskId: String
    @Environment(\.dismiss) private var dismiss
    @State private var userRequest: String = ""

    var body: some View {
        let lockedSteps = wf.original_steps.filter { $0.counts_as_passed }
        let targetTid = anchorTaskId.isEmpty
            ? (wf.original_steps.first(where: { !$0.counts_as_passed })?.task_id ?? wf.active_task_id)
            : anchorTaskId

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BridgeCard(background: BridgeTheme.emeraldSoft, border: BridgeTheme.emeraldBorder) {
                        Text("Các bước đã đạt (khóa cứng 100%, giữ nguyên trong quy trình này)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(BridgeTheme.emerald)
                        if lockedSteps.isEmpty {
                            Text("Chưa có bước nào hoàn thành — Codex sẽ điều chỉnh từ Bước 1.")
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textSecondary)
                        } else {
                            ForEach(lockedSteps) { s in
                                Text("✓ Bước \(s.step_number): \(s.title)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                            }
                        }
                    }

                    BridgeCard(background: BridgeTheme.bgSurface) {
                        Text("Yêu cầu điều chỉnh (không bắt buộc)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        Text("Để trống nếu muốn Codex tự phân tích điểm chặn, các lượt đã chạy và quyền bị từ chối để đề xuất lộ trình mới ngay trong quy trình này.")
                            .font(.system(size: 11.5))
                            .foregroundColor(BridgeTheme.textSecondary)
                        TextEditor(text: $userRequest)
                            .font(.system(size: 13))
                            .frame(minHeight: 110)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSubtle))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                    }

                    BusyActionButton(
                        title: "Nhờ Codex lập phương án điều chỉnh",
                        busyTitle: "Đang gửi yêu cầu...",
                        icon: "sparkles",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("wf_adj_plan"),
                        isEnabled: store.isConnectedToPc && !targetTid.isEmpty,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "wf_adj_plan",
                            action: "streamlined_request_plan_adjustment",
                            payload: [
                                "task_id": .string(targetTid),
                                "user_request": .string(userRequest)
                            ],
                            onResponse: { resp in
                                if resp.ok { dismiss() }
                            }
                        )
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Điều chỉnh kế hoạch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Codex-Planned Workflow Acceptance & Real Carbon Dev Testing Card

private struct WorkflowAcceptanceCardView: View {
    @ObservedObject var store: MobileSyncStore
    let acc: MobileWorkflowAcceptanceDto
    @State private var showReport: Bool = false

    private var statusInfo: (label: String, tone: String) {
        if acc.user_accepted { return ("Đã nghiệm thu", "green") }
        switch acc.status {
        case "running": return ("Đang kiểm thử...", "blue")
        case "passed": return ("Đạt kiểm thử", "green")
        case "failed": return ("Chưa đạt", "red")
        case "needs_review": return ("Cần xem lại", "amber")
        default: return ("Chờ nghiệm thu", "amber")
        }
    }

    var body: some View {
        let info = statusInfo
        let borderColor: Color = (acc.user_accepted || acc.status == "passed")
            ? BridgeTheme.emeraldBorder
            : (acc.status == "failed" ? BridgeTheme.dangerBorder : BridgeTheme.primaryBlueBorder)
        let bgColor: Color = (acc.user_accepted || acc.status == "passed")
            ? BridgeTheme.emeraldSoft
            : (acc.status == "failed" ? BridgeTheme.dangerSoft : BridgeTheme.primaryBlueSoft)

        BridgeCard(background: bgColor, border: borderColor) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nghiệm thu & Kiểm thử (Carbon)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                    if !acc.updated_at_label.isEmpty {
                        Text("Cập nhật \(acc.updated_at_label) · \(acc.active_slot_label)")
                            .font(.system(size: 11))
                            .foregroundColor(BridgeTheme.textMuted)
                    }
                }
                Spacer()
                WrappingStepStatusBadge(label: info.label, tone: info.tone)
            }

            if !acc.scenario_vi.isEmpty {
                Text(acc.scenario_vi)
                    .font(.system(size: 12))
                    .foregroundColor(BridgeTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if acc.acceptance_mode == "dev_video" {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Video mẫu nhẹ CPU để Carbon kiểm thử:")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                    ForEach(acc.video_options) { opt in
                        let selected = acc.selected_video_id == opt.video_id
                        Button {
                            BridgeTheme.tapLight()
                            store.dispatchCommand(
                                busyKey: "acc_vid_\(acc.root_task_id)",
                                action: "streamlined_select_acceptance_video",
                                payload: [
                                    "task_id": .string(acc.root_task_id),
                                    "video_id": .string(opt.video_id)
                                ]
                            )
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                    .font(.system(size: 15))
                                    .foregroundColor(selected ? BridgeTheme.primaryBlue : BridgeTheme.textMuted)
                                Text(opt.label)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(9)
                            .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSurface))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(acc.status == "running" || !store.isConnectedToPc)
                    }
                }
            }

            if acc.status == "running" {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(acc.progress_line.isEmpty ? "Carbon đang kiểm thử môi trường thực tế..." : acc.progress_line)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(BridgeTheme.primaryBlue)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSurface))
            }

            if !acc.verdict_summary_vi.isEmpty {
                Text(acc.verdict_summary_vi)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(
                        acc.status == "passed"
                            ? BridgeTheme.emerald
                            : (acc.status == "failed" ? BridgeTheme.dangerRed : BridgeTheme.amber)
                    )
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !acc.report_markdown.isEmpty {
                HStack(spacing: 8) {
                    Button {
                        BridgeTheme.tapLight()
                        showReport.toggle()
                    } label: {
                        Text(showReport ? "Ẩn báo cáo kiểm thử" : "Xem báo cáo kiểm thử thật")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        BridgeTheme.tapLight()
                        store.copyToClipboard(acc.report_markdown)
                    } label: {
                        Label("Chép", systemImage: "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if showReport {
                    Style3BFormattedDocumentView(
                        store: store,
                        documentId: "wf_acc_\(acc.root_task_id)_\(acc.report_markdown.count)",
                        rawText: acc.report_markdown,
                        isError: acc.status == "failed"
                    )
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.bgSurface))
                }
            }

            if acc.status != "running" {
                BusyActionButton(
                    title: acc.acceptance_mode == "no_dev"
                        ? "Chạy Carbon kiểm thử bổ sung"
                        : "Chạy kiểm thử nghiệm thu (Carbon)",
                    busyTitle: "Đang gửi yêu cầu kiểm thử...",
                    icon: "play.fill",
                    style: (acc.acceptance_mode != "no_dev" && !acc.user_accepted && acc.status != "passed") ? .primaryBlue : .outline,
                    isBusy: store.isActionBusy("acc_run_\(acc.root_task_id)"),
                    isEnabled: store.isConnectedToPc,
                    fullWidth: true
                ) {
                    store.dispatchCommand(
                        busyKey: "acc_run_\(acc.root_task_id)",
                        action: "streamlined_run_carbon_acceptance",
                        payload: [
                            "task_id": .string(acc.root_task_id),
                            "video_id": .string(acc.selected_video_id),
                            "force_dev_video": .bool(acc.acceptance_mode == "dev_video")
                        ]
                    )
                }

                if !acc.user_accepted {
                    BusyActionButton(
                        title: "Xác nhận Nghiệm thu quy trình",
                        icon: "checkmark.seal.fill",
                        style: (acc.acceptance_mode == "no_dev" || acc.status == "passed") ? .emerald : .outline,
                        isBusy: store.isActionBusy("acc_confirm_\(acc.root_task_id)"),
                        isEnabled: store.isConnectedToPc,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "acc_confirm_\(acc.root_task_id)",
                            action: "streamlined_confirm_workflow_acceptance",
                            payload: ["task_id": .string(acc.root_task_id)]
                        )
                    }
                }
            }
        }
    }
}

// MARK: - Preserved Helper Badges & Rows

struct WrappingStepStatusBadge: View {
    let label: String
    let tone: String

    var body: some View {
        let p = BridgeTheme.toneColors(tone)
        Text(label.isEmpty ? "Chưa rõ" : label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(p.fg)
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.bg))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(p.border, lineWidth: 1))
    }
}

struct TurnHistoryRowCard: View {
    let turn: MobileWorkflowTurnDto

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle()
                    .fill(BridgeTheme.toneColors(turn.outcome_tone).fg)
                    .frame(width: 8, height: 8)
                Text("\(turn.time_label) · \(turn.action_label)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                Spacer(minLength: 4)
                StatusPill(text: turn.outcome_label, tone: turn.outcome_tone)
            }
            if !turn.headline.isEmpty {
                Text(turn.headline)
                    .font(.system(size: 11.8))
                    .foregroundColor(BridgeTheme.textSecondary)
                    .lineLimit(2)
                    .padding(.leading, 14)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BridgeTheme.bgSubtle)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
        )
    }
}
