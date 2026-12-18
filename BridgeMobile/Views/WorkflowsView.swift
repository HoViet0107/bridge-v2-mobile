import SwiftUI

// MARK: - Phase 2: Workflows Hub & Detail Flows (05 -> 06/07A/07B -> 08/09 -> 10A/10B -> 11)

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
                    return s.contains("run") || s.contains("progress") || s.contains("ready")
                case .done:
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
        if wf.active_task_id != taskId {
            store.dispatchCommand(
                busyKey: "sel_task_\(taskId)",
                action: "select_task",
                payload: ["task_id": .string(taskId)]
            )
        }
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
                                Text("Theo dõi tiến độ, bước vướng và nghiệm thu")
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

                        // Filter Chips (Wraps neatly, no awkward horizontal banner overflow)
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

                        // Highlight Banner when current workflow is paused / needs user action
                        if !wf.active_task_id.isEmpty && (wf.attention_steps_count > 0 || wf.reverify_steps_count > 0 || wf.banner != nil) {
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
                                            Text("\(wf.active_task_id) · \(stepHint) cần bạn xem")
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
                                    return "Máy chủ hiện chỉ đồng bộ các quy trình đang hoạt động hoặc chờ duyệt. Phê duyệt kế hoạch mới ở tab Tương tác."
                                }
                                return "Thử đổi bộ lọc hoặc phê duyệt kế hoạch trong Kênh Chung / Codex để tạo quy trình."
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
        let userAccepted = task.user_accepted || (activeWorkflow?.user_accepted ?? false)
        let wp = BridgeTheme.workStatusPalette(state: task.state, userAccepted: userAccepted)
        let total = max(activeWorkflow?.total_steps ?? task.total_steps, 1)
        let completed = min(activeWorkflow?.passed_steps_count ?? task.completed_steps, total)
        let progress = Double(completed) / Double(total)
        let attentionCount = activeWorkflow?.attention_steps_count ?? 0

        Button(action: onTap) {
            BridgeCard(
                background: BridgeTheme.bgSurface,
                border: isActiveSelected ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle
            ) {
                HStack(alignment: .top, spacing: 8) {
                    Text(task.task_id)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(BridgeTheme.primaryBlue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(BridgeTheme.primaryBlueSoft))

                    Spacer()

                    Text(task.state_label.isEmpty ? "Đang theo dõi" : task.state_label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(wp.fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(wp.bg))
                        .overlay(Capsule().stroke(wp.border, lineWidth: 1))
                }

                Text(task.title.isEmpty ? task.objective : task.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if !task.blocker_reason.isEmpty {
                    Text(task.blocker_reason)
                        .font(.system(size: 12))
                        .foregroundColor(BridgeTheme.amber)
                        .lineLimit(2)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Tiến độ bước gốc: \(completed)/\(total)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BridgeTheme.textSecondary)
                        Spacer()
                        if attentionCount > 0 {
                            Text("\(attentionCount) bước vướng")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(BridgeTheme.amber)
                        }
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(BridgeTheme.bgSubtle)
                            Capsule()
                                .fill(userAccepted ? BridgeTheme.emerald : (attentionCount > 0 ? BridgeTheme.amber : BridgeTheme.primaryBlue))
                                .frame(width: max(6, geo.size.width * CGFloat(progress)))
                        }
                    }
                    .frame(height: 6)
                }

                HStack(spacing: 8) {
                    Label("\(task.target_paths.count) tệp phạm vi", systemImage: "doc.text")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(BridgeTheme.textMuted)
                    Spacer()
                    Text("Xem chi tiết ›")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(BridgeTheme.primaryBlue)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 06 / 07A / 07B Workflow Detail Vertical Timeline (Hides Tab Bar)

struct WorkflowDetailTimelineView: View {
    @ObservedObject var store: MobileSyncStore
    let taskId: String
    @Environment(\.dismiss) private var dismiss

    @State private var selectedStepForFlowcard: MobileOriginalStepDto? = nil
    @State private var inspectedTurn: WorkflowsView.InspectedTurnSelection? = nil
    @State private var inspectedOperation: MobileWorkflowStepDto? = nil
    @State private var activeScopeSheetItem: WorkflowsView.ScopeReviewSheetItem? = nil
    @State private var manualScopeTargetStep: MobileOriginalStepDto? = nil
    @State private var showFastAcceptConfirm: Bool = false
    @State private var showCancelConfirm: Bool = false
    @State private var showStepsInspectorDrawer: Bool = false
    @State private var pendingBannerConfirmAction: MobileBannerActionDto? = nil

    private var wf: MobileWorkflowsDto { store.state.workflows }
    private var isSyncedActiveTask: Bool { wf.active_task_id == taskId }

    private var taskSummary: MobileTaskSummaryDto? {
        wf.tasks.first(where: { $0.task_id == taskId })
    }

    var body: some View {
        let wp = BridgeTheme.workStatusPalette(
            state: taskSummary?.state ?? wf.control_state,
            userAccepted: wf.user_accepted
        )

        VStack(spacing: 0) {
            // Custom Sub-header (< Quay lại + TASK ID + Acceptance jump)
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

                VStack(alignment: .leading, spacing: 1) {
                    Text(taskId)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(BridgeTheme.textPrimary)
                    Text(wf.active_task_title.isEmpty ? (taskSummary?.title ?? "Chi tiết quy trình") : wf.active_task_title)
                        .font(.system(size: 11.5))
                        .foregroundColor(BridgeTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text(wf.active_task_state_label.isEmpty ? (taskSummary?.state_label ?? "Đang xử lý") : wf.active_task_state_label)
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
                BridgeCard(background: BridgeTheme.bgSurface) {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Đang đồng bộ chi tiết quy trình \(taskId) từ Bridge PC...")
                            .font(.system(size: 13))
                            .foregroundColor(BridgeTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
                .padding(14)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            // 1. Separated Execution Mode & Control Deck (Fixes A07 crowded controls!)
                            controlDeckCard(proxy: proxy)

                            // 2. Single Attention / Blocker Banner (No horizontal scrolling banner!)
                            if wf.attention_steps_count > 0 || wf.reverify_steps_count > 0 || wf.banner != nil || !wf.banner_text.isEmpty {
                                blockerAlertBanner(proxy: proxy)
                            }

                            // 3. Summary & 4-Bucket Counters
                            summaryProgressCard

                            // 4. Vertical Original Step Timeline (06 / 07A / 07B)
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(wf.workflow_group_title.isEmpty ? "Các bước gốc (\(wf.original_steps.count))" : wf.workflow_group_title)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                    Spacer()
                                    if !wf.active_task_steps.isEmpty {
                                        Button {
                                            BridgeTheme.tapLight()
                                            showStepsInspectorDrawer = true
                                        } label: {
                                            Text("Lượt con (\(wf.active_task_steps.count)) ›")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundColor(BridgeTheme.primaryBlue)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                ForEach(Array(wf.original_steps.enumerated()), id: \.element.id) { idx, step in
                                    WorkflowTimelineStepRow(
                                        store: store,
                                        wf: wf,
                                        step: step,
                                        isLast: idx == wf.original_steps.count - 1,
                                        onOpenFlowcardDetail: {
                                            selectedStepForFlowcard = step
                                        },
                                        onOpenScopeReview: { scope in
                                            activeScopeSheetItem = WorkflowsView.ScopeReviewSheetItem(taskId: step.task_id, scope: scope)
                                        },
                                        onOpenManualScope: {
                                            manualScopeTargetStep = step
                                        },
                                        onSelectTurn: { turn in
                                            inspectedTurn = WorkflowsView.InspectedTurnSelection(
                                                stepNumber: step.step_number,
                                                stepTitle: step.title,
                                                stepTargetPaths: step.target_paths,
                                                turn: turn
                                            )
                                        }
                                    )
                                    .id("orig_step_\(step.task_id)")
                                }
                            }

                            // 5. Screen 11: 4-Gate Acceptance & Local VCP Commit Deck
                            acceptanceFourGatesCard
                                .id("ACCEPTANCE_GATES")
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
                            if !wf.attention_task_id.isEmpty && !store.pendingFocusTaskId.isEmpty {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    proxy.scrollTo("orig_step_\(wf.attention_task_id)", anchor: .center)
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
                }
            )
        }
        .sheet(item: $inspectedTurn) { selection in
            TurnReportSheetView(store: store, initialSelection: selection)
        }
        .sheet(item: $inspectedOperation) { op in
            StepInspectorSheetView(store: store, operationId: op.operation_id, initialStep: op)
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
        .sheet(isPresented: $showStepsInspectorDrawer) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(wf.active_task_steps) { op in
                            Button {
                                showStepsInspectorDrawer = false
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    inspectedOperation = op
                                }
                            } label: {
                                WorkflowStepCardView(step: op)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                }
                .background(BridgeTheme.bgCanvas)
                .navigationTitle("Chi tiết lượt điều phối (\(wf.active_task_steps.count))")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") { showStepsInspectorDrawer = false }
                    }
                }
            }
        }
        .alert("Xác nhận Chốt Đạt khi còn ca chưa PASS?", isPresented: $showFastAcceptConfirm) {
            Button("Hủy", role: .cancel) {}
            Button("Chấp nhận & Chốt Đạt", role: .destructive) {
                store.dispatchCommand(
                    busyKey: "wf_fast_accept",
                    action: "fast_accept_verified",
                    payload: ["task_id": .string(wf.active_task_id)]
                )
            }
        } message: {
            Text(wf.fast_accept_warning_note.isEmpty
                 ? "Vẫn còn kiểm chứng chưa đạt toàn bộ. Hãy xác nhận bạn chấp nhận phạm vi hiện tại."
                 : wf.fast_accept_warning_note)
        }
        .alert("Dừng toàn bộ quy trình?", isPresented: $showCancelConfirm) {
            Button("Không", role: .cancel) {}
            Button("Dừng quy trình", role: .destructive) {
                store.cancelLocalAndRemote(
                    busyKey: "wf_cancel",
                    remoteCancelAction: "cancel_orchestration"
                )
            }
        } message: {
            Text("Thao tác này dừng lượt điều phối hiện tại nhưng vẫn giữ nguyên dữ liệu lịch sử.")
        }
        .alert(
            pendingBannerConfirmAction?.label ?? "Xác nhận thao tác?",
            isPresented: Binding(
                get: { pendingBannerConfirmAction != nil },
                set: { if !$0 { pendingBannerConfirmAction = nil } }
            )
        ) {
            Button("Hủy", role: .cancel) {
                pendingBannerConfirmAction = nil
            }
            Button("Xác nhận", role: .destructive) {
                if let act = pendingBannerConfirmAction {
                    pendingBannerConfirmAction = nil
                    executeBannerAction(act)
                }
            }
        } message: {
            Text(pendingBannerConfirmAction?.confirm_prompt ?? "")
        }
    }

    private func executeBannerAction(_ act: MobileBannerActionDto) {
        if let tab = act.navigate_tab {
            store.selectedTab = tab
        }
        guard !act.command.isEmpty else { return }
        store.dispatchCommand(
            busyKey: "banner_\(act.id)",
            action: act.command,
            payload: act.payload
        )
    }

    private func bannerButtonStyle(_ raw: String) -> BusyActionButton.StyleKind {
        switch raw.lowercased() {
        case "success": return .emerald
        case "warning": return .amber
        case "danger": return .danger
        case "secondary": return .outline
        default: return .primaryBlue
        }
    }

    // MARK: - Subviews inside WorkflowDetailTimelineView

    @ViewBuilder
    private func controlDeckCard(proxy: ScrollViewProxy) -> some View {
        BridgeCard(background: BridgeTheme.bgSurface) {
            // Row 1: Execution Mode Segmented Pill (Separated from Run/Pause/Stop)
            HStack {
                Text("Chế độ thực thi")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(BridgeTheme.textSecondary)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(["manual", "auto"], id: \.self) { modeKey in
                        let isSelected = wf.execution_mode.lowercased() == modeKey
                        let label = modeKey == "auto" ? "Tự động" : "Thủ công"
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
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(isSelected ? .white : BridgeTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(isSelected ? BridgeTheme.primaryBlue : Color.clear))
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isActionBusy("wf_mode"))
                    }
                }
                .padding(3)
                .background(Capsule().fill(BridgeTheme.bgSubtle))
            }

            Divider().overlay(BridgeTheme.borderSubtle)

            // Row 2: Run / Pause / Resume / Stop & Acceptance Jump in clean 2-column grid (zero clipping!)
            let showRun = wf.is_paused || wf.control_state.lowercased().contains("run") || wf.can_run_primary
            let showStop = wf.action_busy || wf.control_state.lowercased().contains("run")
            let colCount = (showRun && showStop) ? 2 : (showRun ? 2 : 1)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: colCount),
                spacing: 8
            ) {
                if wf.is_paused {
                    BusyActionButton(
                        title: "Tiếp tục",
                        icon: "play.fill",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("wf_resume"),
                        fullWidth: true
                    ) {
                        store.dispatchCommand(busyKey: "wf_resume", action: "resume_orchestration")
                    }
                } else if wf.control_state.lowercased().contains("run") {
                    BusyActionButton(
                        title: "Tạm dừng",
                        icon: "pause.fill",
                        style: .amber,
                        isBusy: store.isActionBusy("wf_pause"),
                        fullWidth: true
                    ) {
                        store.dispatchCommand(busyKey: "wf_pause", action: "pause_orchestration")
                    }
                } else if wf.can_run_primary {
                    BusyActionButton(
                        title: wf.run_button_label.isEmpty ? "Chạy bước kế" : wf.run_button_label,
                        icon: "play.fill",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("wf_run") || wf.action_busy,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "wf_run",
                            action: "run_primary_step",
                            payload: ["task_id": .string(wf.active_task_id)]
                        )
                    }
                }

                if showStop {
                    BusyActionButton(
                        title: "Dừng quy trình",
                        icon: "stop.fill",
                        style: .danger,
                        isBusy: wf.is_cancelling || store.isActionBusy("wf_cancel"),
                        fullWidth: true
                    ) {
                        showCancelConfirm = true
                    }
                }

                BusyActionButton(
                    title: "Nghiệm thu (11)",
                    icon: "checkmark.seal",
                    style: .outline,
                    fullWidth: true
                ) {
                    withAnimation {
                        proxy.scrollTo("ACCEPTANCE_GATES", anchor: .top)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func blockerAlertBanner(proxy: ScrollViewProxy) -> some View {
        let bannerTitle = wf.banner?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = !bannerTitle.isEmpty ? bannerTitle : (wf.attention_step_number > 0 ? "Đang chờ bạn xử lý bước \(wf.attention_step_number)" : "Quy trình đang tạm dừng")
        let bannerBody = wf.banner?.body.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let detail = !bannerBody.isEmpty ? bannerBody : (!wf.attention_callout.isEmpty ? wf.attention_callout : wf.banner_text)
        let isErr = (wf.banner?.tone ?? wf.banner_kind) == "red"

        BridgeCard(
            background: isErr ? BridgeTheme.dangerSoft : BridgeTheme.amberSoft,
            border: isErr ? BridgeTheme.dangerBorder : BridgeTheme.amberBorder
        ) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(isErr ? BridgeTheme.dangerRed : BridgeTheme.amber)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 12.5))
                            .foregroundColor(BridgeTheme.textSecondary)
                    }
                }
                Spacer(minLength: 4)
            }
            let actions = wf.banner?.actions ?? []
            if !actions.isEmpty {
                let gridCols = actions.count >= 2 && actions.allSatisfy({ $0.label.count <= 26 }) ? 2 : 1
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: gridCols),
                    spacing: 8
                ) {
                    ForEach(actions) { act in
                        BusyActionButton(
                            title: act.label,
                            busyTitle: act.busy_label,
                            style: bannerButtonStyle(act.style),
                            isBusy: store.isActionBusy("banner_\(act.id)"),
                            isEnabled: act.enabled && !wf.action_busy,
                            fullWidth: true
                        ) {
                            if let prompt = act.confirm_prompt, !prompt.isEmpty {
                                pendingBannerConfirmAction = act
                            } else {
                                executeBannerAction(act)
                            }
                        }
                    }
                }
            }
            if !wf.attention_task_id.isEmpty {
                Button {
                    BridgeTheme.tapLight()
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo("orig_step_\(wf.attention_task_id)", anchor: .center)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("Xem ngay bước \(wf.attention_step_number > 0 ? "\(wf.attention_step_number)" : "đang vướng")")
                    }
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(BridgeTheme.primaryBlue)
                    .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var summaryProgressCard: some View {
        let total = max(wf.total_steps, max(wf.original_steps.count, 1))
        let passed = min(wf.passed_steps_count, total)
        let ratio = Double(passed) / Double(total)

        BridgeCard(background: BridgeTheme.bgSurface) {
            HStack {
                Text("Tiến độ: \(passed)/\(total) bước đạt kiểm tra")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                Spacer()
                Text(wf.user_accepted ? "Đã nghiệm thu" : "Chưa nghiệm thu")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(wf.user_accepted ? BridgeTheme.emerald : BridgeTheme.amber)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(BridgeTheme.bgSubtle)
                    Capsule()
                        .fill(wf.user_accepted ? BridgeTheme.emerald : BridgeTheme.amber)
                        .frame(width: max(6, geo.size.width * CGFloat(ratio)))
                }
            }
            .frame(height: 8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    StatusPill(text: "\(wf.passed_steps_count) đạt KT", tone: wf.user_accepted ? "green" : "blue", showDot: false)
                    if wf.attention_steps_count > 0 {
                        StatusPill(text: "\(wf.attention_steps_count) cần xử lý", tone: "amber", showDot: false)
                    }
                    if wf.reverify_steps_count > 0 {
                        StatusPill(text: "\(wf.reverify_steps_count) KT lại", tone: "amber", showDot: false)
                    }
                    if wf.pending_steps_count > 0 {
                        StatusPill(text: "\(wf.pending_steps_count) đang chờ", tone: "gray", showDot: false)
                    }
                }
            }
        }
    }

    // MARK: - 11: 4-Gate Acceptance & Local VCP Deck

    @ViewBuilder
    private var acceptanceFourGatesCard: some View {
        BridgeCard(
            background: BridgeTheme.bgSurface,
            border: wf.user_accepted ? BridgeTheme.emeraldBorder : BridgeTheme.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 17))
                        .foregroundColor(wf.user_accepted ? BridgeTheme.emerald : BridgeTheme.primaryBlue)
                    Text("4 Cổng Nghiệm thu & Lưu cục bộ (11)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                }

                AcceptanceGateRow(
                    number: 1,
                    title: "Kiểm chứng độc lập (Carbon)",
                    detail: "\(wf.passed_steps_count)/\(max(wf.total_steps, 1)) bước đạt kiểm tra",
                    passed: wf.passed_steps_count == max(wf.total_steps, 1) && wf.attention_steps_count == 0 && wf.reverify_steps_count == 0,
                    blockedWarning: wf.fast_accept_has_unpassed_cases ? wf.fast_accept_warning_note : ""
                )

                AcceptanceGateRow(
                    number: 2,
                    title: "Duyệt kỹ thuật (DA2 · Codex)",
                    detail: wf.tech_accepted ? "Codex đã duyệt kỹ thuật" : "Chờ duyệt kỹ thuật trước khi nghiệm thu",
                    passed: wf.tech_accepted,
                    blockedWarning: ""
                )

                AcceptanceGateRow(
                    number: 3,
                    title: "Nghiệm thu cuối cùng (DA3 · Bạn)",
                    detail: wf.user_accepted ? "Bạn đã nghiệm thu — Quy trình hoàn tất" : "Chỉ chuyển xanh sau khi bạn xác nhận nghiệm thu",
                    passed: wf.user_accepted,
                    blockedWarning: ""
                )

                AcceptanceGateRow(
                    number: 4,
                    title: "Lưu thay đổi cục bộ (VCP)",
                    detail: wf.vcp_commit_summary.isEmpty ? "Commit cục bộ an toàn, không tự push lên remote" : wf.vcp_commit_summary,
                    passed: false,
                    blockedWarning: ""
                )

                // Explicit Action Buttons Preserved
                VStack(spacing: 8) {
                    if !wf.tech_accepted {
                        BusyActionButton(
                            title: "Duyệt kỹ thuật (DA2)",
                            systemImage: "checkmark.shield",
                            isBusy: store.isActionBusy("wf_acc_tech"),
                            tint: BridgeTheme.primaryBlue
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_acc_tech",
                                action: "accept_task_tech",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if wf.tech_accepted && !wf.user_accepted {
                        BusyActionButton(
                            title: "Nghiệm thu quy trình (DA3)",
                            systemImage: "checkmark.seal.fill",
                            isBusy: store.isActionBusy("wf_acc_user"),
                            tint: BridgeTheme.emerald
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_acc_user",
                                action: "accept_task_user",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if wf.can_fast_accept_verified && !wf.user_accepted {
                        BusyActionButton(
                            title: wf.fast_accept_has_unpassed_cases ? "Chốt Đạt (còn ca chưa PASS)" : "Chốt Đạt nhanh",
                            systemImage: "bolt.shield",
                            isBusy: store.isActionBusy("wf_fast_accept"),
                            tint: BridgeTheme.amber
                        ) {
                            if wf.fast_accept_has_unpassed_cases {
                                showFastAcceptConfirm = true
                            } else {
                                store.dispatchCommand(
                                    busyKey: "wf_fast_accept",
                                    action: "fast_accept_verified",
                                    payload: ["task_id": .string(wf.active_task_id)]
                                )
                            }
                        }
                    }

                    if wf.can_accept_existing_targets && !wf.user_accepted {
                        BusyActionButton(
                            title: "Chấp nhận tệp mục tiêu hiện có",
                            systemImage: "doc.badge.checkmark",
                            isBusy: store.isActionBusy("wf_acc_targets"),
                            tint: BridgeTheme.textSecondary
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_acc_targets",
                                action: "accept_existing_targets",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if wf.can_vcp_commit {
                        BusyActionButton(
                            title: "Lưu commit cục bộ (VCP)",
                            systemImage: "tray.and.arrow.down.fill",
                            isBusy: store.isActionBusy("wf_vcp"),
                            tint: BridgeTheme.primaryBlue
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_vcp",
                                action: "vcp_local_commit",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }
}

private struct AcceptanceGateRow: View {
    let number: Int
    let title: String
    let detail: String
    let passed: Bool
    let blockedWarning: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: passed ? "checkmark.circle.fill" : "\(number).circle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(passed ? BridgeTheme.emerald : (!blockedWarning.isEmpty ? BridgeTheme.amber : BridgeTheme.textMuted))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(BridgeTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundColor(BridgeTheme.textSecondary)
                if !blockedWarning.isEmpty {
                    Text(blockedWarning)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(BridgeTheme.amber)
                }
            }
        }
    }
}

// MARK: - Vertical Timeline Step Row (06 / 07A / 07B / 09 Preview / 10A)

private struct WorkflowTimelineStepRow: View {
    @ObservedObject var store: MobileSyncStore
    let wf: MobileWorkflowsDto
    let step: MobileOriginalStepDto
    let isLast: Bool
    let onOpenFlowcardDetail: () -> Void
    let onOpenScopeReview: (MobileScopeExpansionDto) -> Void
    let onOpenManualScope: () -> Void
    let onSelectTurn: (MobileWorkflowTurnDto) -> Void

    @State private var showTurns: Bool = false
    @State private var showAllScopePaths: Bool = false

    private var dotPalette: (fg: Color, bg: Color, border: Color) {
        if step.counts_as_passed {
            return BridgeTheme.workStatusPalette(state: wf.user_accepted ? "user_accepted" : "running", userAccepted: wf.user_accepted)
        }
        if step.needs_attention || step.needs_reverify || step.scope_expansion?.status == "pending" {
            return BridgeTheme.workStatusPalette(state: "blocked", userAccepted: false)
        }
        return BridgeTheme.workStatusPalette(state: step.status_kind, userAccepted: false)
    }

    var body: some View {
        let p = dotPalette
        let flowError = store.scopeFlowcardErrors[step.task_id] ?? ""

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
                            } else if step.needs_attention || step.needs_reverify {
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
                        .fill(BridgeTheme.borderSubtle)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 4)
                }
            }
            .frame(width: 28)

            // Step Card
            BridgeCard(
                background: BridgeTheme.bgSurface,
                border: (step.needs_attention || step.needs_reverify) ? BridgeTheme.amberBorder : BridgeTheme.borderSubtle
            ) {
                // Header: Title & Status
                Button(action: onOpenFlowcardDetail) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 6) {
                            Text("Bước \(step.step_number): \(step.title)")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(BridgeTheme.textPrimary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            WrappingStepStatusBadge(label: step.status_label, tone: step.status_tone)
                        }

                        if !step.latest_actor.isEmpty || !step.latest_time_label.isEmpty {
                            Text("\(step.latest_actor) · \(step.latest_time_label) · \(step.turns.count) lượt")
                                .font(.system(size: 11.5))
                                .foregroundColor(BridgeTheme.textMuted)
                        }
                    }
                }
                .buttonStyle(.plain)

                // Prior Acceptance Note (Preserved transparently when Needs Recheck!)
                if !step.prior_acceptance_note.isEmpty {
                    Text(step.prior_acceptance_note)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(BridgeTheme.textSecondary)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(BridgeTheme.bgSubtle))
                }

                // Issue / Blocker Callout (Uses warning triangle icon cleanly — never green check on error!)
                if !step.issue_headline.isEmpty || !step.impact_summary.isEmpty || !step.action_needed.isEmpty {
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
                        if !step.action_needed.isEmpty {
                            Text("Cần làm: \(step.action_needed)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(BridgeTheme.amber)
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.amberSoft))
                }

                // 07A / 10A / 10B: Scope Expansion Cards on Flowcard (Strict 2-Step DA3 -> Repair Run)
                if let se = step.scope_expansion {
                    scopeExpansionCard(se: se, flowError: flowError)
                }

                // Always allow adding another file manually when step is blocked/attention and not pending DA3 review
                if (step.needs_attention || step.scope_expansion != nil)
                    && step.scope_expansion?.status != "pending"
                    && !wf.action_busy
                {
                    Button(action: onOpenManualScope) {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                            Text("Chọn thêm tệp vào phạm vi từ workspace")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(BridgeTheme.primaryBlue)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.primaryBlueSoft))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                // 07B: Inline Blocker Resolution Buttons (Preserving existing orchestration commands)
                let needsReassessAction = step.needs_reassessment
                    || (wf.banner_kind == "reassessment" && step.task_id == wf.active_task_id)
                if (step.needs_attention || step.needs_reverify || needsReassessAction)
                    && wf.attention_task_id == step.task_id
                    && !wf.action_busy
                {
                    VStack(spacing: 8) {
                        if needsReassessAction {
                            BusyActionButton(
                                title: "Ghi nhận tái đánh giá (\(step.reassessment_budget_label))",
                                icon: "arrow.triangle.2.circlepath",
                                style: .amber,
                                isBusy: store.isActionBusy("wf_reassess"),
                                fullWidth: true
                            ) {
                                store.dispatchCommand(
                                    busyKey: "wf_reassess",
                                    action: "reassess_task",
                                    payload: ["task_id": .string(step.task_id)]
                                )
                            }
                        }

                        if wf.codex_connected_for_mediation {
                            BusyActionButton(
                                title: "Nhờ Codex hòa giải vướng mắc",
                                icon: "sparkles",
                                style: .primaryBlue,
                                isBusy: store.isActionBusy("wf_codex_med"),
                                fullWidth: true
                            ) {
                                store.dispatchCommand(
                                    busyKey: "wf_codex_med",
                                    action: "resolve_via_codex",
                                    payload: ["task_id": .string(step.task_id)]
                                )
                            }
                        }

                        let secondRowCols = (!needsReassessAction && step.needs_reverify) ? 2 : 1
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: secondRowCols),
                            spacing: 8
                        ) {
                            BusyActionButton(
                                title: "Cấp quyền & Chạy lại",
                                icon: "lock.open.fill",
                                style: .amber,
                                isBusy: store.isActionBusy("wf_grant"),
                                fullWidth: true
                            ) {
                                store.dispatchCommand(
                                    busyKey: "wf_grant",
                                    action: "user_grant_and_rerun",
                                    payload: ["task_id": .string(step.task_id)]
                                )
                            }

                            if !needsReassessAction && step.needs_reverify {
                                BusyActionButton(
                                    title: "Tái đánh giá",
                                    icon: "arrow.clockwise",
                                    style: .primaryBlue,
                                    isBusy: store.isActionBusy("wf_reassess"),
                                    fullWidth: true
                                ) {
                                    store.dispatchCommand(
                                        busyKey: "wf_reassess",
                                        action: "reassess_task",
                                        payload: ["task_id": .string(step.task_id)]
                                    )
                                }
                            }
                        }
                    }
                }

                // Bottom Bar: Open Flowcard Detail (08) + Expand Turns History (09)
                HStack(spacing: 10) {
                    Button(action: onOpenFlowcardDetail) {
                        Text("Chi tiết Flowcard ›")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                            .frame(minHeight: 34)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if !step.turns.isEmpty {
                        Button {
                            BridgeTheme.tapLight()
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showTurns.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(showTurns ? "Ẩn lịch sử" : "Xem \(step.turns.count) lượt")
                                Image(systemName: showTurns ? "chevron.up" : "chevron.down")
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(BridgeTheme.textSecondary)
                            .frame(minHeight: 34)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if showTurns {
                    VStack(spacing: 6) {
                        ForEach(step.turns) { turn in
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
    private func scopeExpansionCard(se: MobileScopeExpansionDto, flowError: String) -> some View {
        let isPending = se.status == "pending"
        let isApprovedSaved = se.status == "approved"
        let candidateCount = max(1, (!se.candidate_paths.isEmpty ? se.candidate_paths : se.proposed_add_paths).count)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                StatusPill(
                    text: isPending ? "Chờ duyệt thêm \(candidateCount) tệp" : (isApprovedSaved ? "Đã lưu phạm vi · \(se.current_paths.count) tệp" : se.status),
                    tone: isPending ? "amber" : (isApprovedSaved ? "green" : "red"),
                    showDot: isPending
                )
                Spacer()
                if !se.score_badge.isEmpty {
                    Text(se.score_badge)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(BridgeTheme.textPrimary)
                }
            }

            if !se.reason.isEmpty {
                Text(se.reason)
                    .font(.system(size: 12))
                    .foregroundColor(BridgeTheme.textSecondary)
            }

            if !se.proposed_add_paths.isEmpty && isPending {
                ForEach(se.proposed_add_paths.prefix(3), id: \.self) { p in
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 11))
                            .foregroundColor(BridgeTheme.primaryBlue)
                        Text(p)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(BridgeTheme.textPrimary)
                    }
                }
            } else if isApprovedSaved {
                let shownPaths = (showAllScopePaths || se.current_paths.count <= 4)
                    ? se.current_paths
                    : Array(se.current_paths.suffix(4))
                ForEach(shownPaths, id: \.self) { p in
                    HStack(spacing: 6) {
                        Image(systemName: "doc.badge.checkmark")
                            .font(.system(size: 11))
                            .foregroundColor(BridgeTheme.emerald)
                        Text(p)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(BridgeTheme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if se.current_paths.count > 4 {
                    Button {
                        BridgeTheme.tapLight()
                        showAllScopePaths.toggle()
                    } label: {
                        Text(showAllScopePaths
                             ? "Thu gọn danh sách tệp"
                             : "Xem tất cả \(se.current_paths.count) tệp (đang hiện 4 tệp mới nhất)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                            .frame(minHeight: 28)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !flowError.isEmpty {
                Text(flowError)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(BridgeTheme.dangerRed)
            }

            if isPending {
                Button {
                    BridgeTheme.tapLight()
                    onOpenScopeReview(se)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                        Text("Xem và duyệt \(candidateCount) tệp")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.primaryBlue))
                }
                .buttonStyle(.plain)
            } else if isApprovedSaved {
                if step.needs_reassessment || !se.can_run_repair_step {
                    Text("Cần bấm 'Ghi nhận tái đánh giá (\(step.reassessment_budget_label))' trước khi chạy bước sửa.")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(BridgeTheme.amber)
                }
                BusyActionButton(
                    title: "Chạy bước sửa",
                    icon: "play.fill",
                    style: .primaryBlue,
                    isBusy: store.isActionBusy("run_repair_\(step.task_id)"),
                    isEnabled: se.can_run_repair_step && !step.needs_reassessment && !wf.action_busy,
                    fullWidth: true
                ) {
                    store.runRepairStepAfterScope(
                        taskId: step.task_id,
                        approvalId: se.approval_id,
                        onError: { _ in },
                        onSuccess: {}
                    )
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isPending ? BridgeTheme.amberSoft : (isApprovedSaved ? BridgeTheme.emeraldSoft : BridgeTheme.dangerSoft))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(isPending ? BridgeTheme.amberBorder : (isApprovedSaved ? BridgeTheme.emeraldBorder : BridgeTheme.dangerBorder), lineWidth: 1)
        )
    }
}

// MARK: - 08 Flowcard Step Detail Sheet

struct FlowcardStepDetailSheet: View {
    @ObservedObject var store: MobileSyncStore
    let step: MobileOriginalStepDto
    let onSelectTurn: (MobileWorkflowTurnDto) -> Void
    let onOpenScopeReview: (MobileScopeExpansionDto) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        HStack {
                            Text("Bước \(step.step_number)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                            Spacer()
                            WrappingStepStatusBadge(label: step.status_label, tone: step.status_tone)
                        }
                        Text(step.full_title.isEmpty ? step.title : step.full_title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        if !step.objective.isEmpty {
                            Text(step.objective)
                                .font(.system(size: 13.5))
                                .foregroundColor(BridgeTheme.textSecondary)
                        }
                    }

                    if step.has_fix_proposal && !step.fix_proposal_text.isEmpty {
                        BridgeCard(background: BridgeTheme.primaryBlueSoft, border: BridgeTheme.primaryBlueBorder) {
                            Text("Đề nghị sửa từ kiểm chứng")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(BridgeTheme.primaryBlue)
                            Style3BFormattedDocumentView(
                                store: store,
                                documentId: "fix_\(step.task_id)_\(step.fix_proposal_turn_id)",
                                rawText: step.fix_proposal_text
                            )
                        }
                    }

                    if step.needs_reassessment {
                        BusyActionButton(
                            title: "Ghi nhận tái đánh giá (\(step.reassessment_budget_label))",
                            icon: "arrow.triangle.2.circlepath",
                            style: .amber,
                            isBusy: store.isActionBusy("wf_reassess"),
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_reassess",
                                action: "reassess_task",
                                payload: ["task_id": .string(step.task_id)]
                            )
                        }
                    }

                    if let se = step.scope_expansion, se.status == "pending" {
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
                        Text("Tệp mục tiêu (\(step.target_paths.count))")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        if step.target_paths.isEmpty {
                            Text("Chưa giới hạn tệp mục tiêu.")
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textMuted)
                        } else {
                            ForEach(step.target_paths, id: \.self) { path in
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
                        Text("Lịch sử các lượt chạy (\(step.turns.count))")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)
                        if step.turns.isEmpty {
                            Text("Bước này chưa có lượt chạy nào.")
                                .font(.system(size: 12))
                                .foregroundColor(BridgeTheme.textMuted)
                        } else {
                            ForEach(step.turns) { turn in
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
            .navigationTitle("Chi tiết Flowcard (08)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Preserved Helper Badges & Rows (WrappingStepStatusBadge, TurnHistoryRowCard)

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
