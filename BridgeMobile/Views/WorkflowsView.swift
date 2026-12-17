import SwiftUI

struct WorkflowsView: View {
    @ObservedObject var store: MobileSyncStore

    /// Stable user-controlled expanded original steps (`task_id` set).
    /// Incoming WebSocket snapshots NEVER auto-scroll or close steps the user is reading!
    @State private var expandedStepTaskIds: Set<String> = []
    /// Per-step collapsed-by-default turn history (`task_id` set where `"Xem N lượt hoạt động"` is open).
    @State private var expandedTurnHistoryTaskIds: Set<String> = []
    /// Read-only fix proposal inline toggle (`task_id` set). Viewing NEVER grants permissions or runs any step!
    @State private var openFixProposalTaskIds: Set<String> = []
    /// Context key to auto-expand the active/blocked step ONCE when switching workflow groups, without overriding user scroll later.
    @State private var initializedGroupKey: String = ""

    @State private var inspectedTurnSelection: InspectedTurnSelection?
    @State private var inspectedLegacyStep: MobileWorkflowStepDto?
    @State private var pendingConfirmedAction: MobileBannerActionDto?
    @State private var reviewedScopeStep: ScopeReviewSheetItem?
    @State private var manualScopeTargetStep: MobileOriginalStepDto?

    struct ScopeReviewSheetItem: Identifiable, Equatable {
        let taskId: String
        let stepTitle: String
        let scope: MobileScopeExpansionDto
        var id: String { "\(taskId)::\(scope.approval_id)" }
    }

    private var wf: MobileWorkflowsDto {
        store.state.workflows
    }

    private let executionModes: [(id: String, label: String)] = [
        ("read_only", "Chỉ Đọc & Lập kế hoạch"),
        ("manual", "Chạy Từng Bước"),
        ("selected_task", "Tự động: Tác vụ đang chọn"),
        ("bounded_auto", "Tự động: Hàng đợi")
    ]

    struct InspectedTurnSelection: Identifiable, Equatable {
        let stepNumber: Int
        let stepTitle: String
        let stepTargetPaths: [String]
        let turn: MobileWorkflowTurnDto

        var id: String { "\(turn.task_id)::\(turn.turn_id)" }
    }

    var body: some View {
        let primaryBusy = wf.action_busy || store.isActionBusy("wf_run_primary")
        let isCancelling = wf.is_cancelling || store.isActionBusy("wf_cancel")
        let groupKey = "\(store.state.active_project_id)::\(wf.original_steps.first?.task_id ?? wf.active_task_id)"

        VStack(spacing: 0) {
            TopSyncHeaderBar(store: store)
            Divider().overlay(BridgeTheme.borderSubtle)

            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // 1. Top Workflow Selector, Progress Header & Execution Controls (`Bridge V2 Workflow Review Screen-iphone.png`)
                        topWorkflowProgressCard(primaryBusy: primaryBusy, isCancelling: isCancelling)

                        // 2. Clickable Warning Banner (`⚠️ Đang chờ bạn xử lý bước X.`) -> jumps directly to the blocked / needs-reverify step!
                        if !wf.attention_callout.isEmpty && !wf.attention_task_id.isEmpty {
                            Button {
                                Haptics.tapLight()
                                expandedStepTaskIds.insert(wf.attention_task_id)
                                withAnimation(.easeInOut(duration: 0.24)) {
                                    scrollProxy.scrollTo("orig_step_\(wf.attention_task_id)", anchor: .top)
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    ZStack {
                                        Circle()
                                            .fill(BridgeTheme.amber)
                                            .frame(width: 24, height: 24)
                                        Text("!")
                                            .font(.system(size: 13, weight: .heavy))
                                            .foregroundStyle(.white)
                                    }

                                    Text(wf.attention_callout)
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(Color(red: 0.45, green: 0.24, blue: 0.04))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .multilineTextAlignment(.leading)

                                    Spacer(minLength: 4)

                                    Image(systemName: "arrow.down.circle.fill")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(BridgeTheme.amber)
                                }
                                .padding(.horizontal, 13)
                                .padding(.vertical, 11)
                                .background(BridgeTheme.amberSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .stroke(BridgeTheme.amberBorder, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        // 3. Preserved Server-Driven / Contextual Action Controls (Write approval, Codex DA2, Reassessment, Acceptance, VCP)
                        if let dynamicBanner = wf.banner {
                            serverDrivenBannerCard(dynamicBanner, primaryBusy: primaryBusy)
                        } else if !wf.banner_text.isEmpty {
                            contextualBannerCard(primaryBusy: primaryBusy)
                        }

                        // 4. Vertical Single-Column Original-Step Tree (`Bridge V2 Workflow Review Screen-iphone.png`)
                        if !wf.original_steps.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(wf.original_steps.enumerated()), id: \.element.id) { idx, step in
                                    let isLast = (idx + 1 == wf.original_steps.count)
                                    OriginalStepVerticalRowView(
                                        store: store,
                                        step: step,
                                        isExpanded: expandedStepTaskIds.contains(step.task_id),
                                        isTurnHistoryExpanded: expandedTurnHistoryTaskIds.contains(step.task_id),
                                        isFixProposalOpen: openFixProposalTaskIds.contains(step.task_id),
                                        isLastStep: isLast,
                                        onToggleExpand: {
                                            Haptics.tapLight()
                                            if expandedStepTaskIds.contains(step.task_id) {
                                                expandedStepTaskIds.remove(step.task_id)
                                            } else {
                                                expandedStepTaskIds.insert(step.task_id)
                                            }
                                        },
                                        onToggleTurnHistory: {
                                            Haptics.tapLight()
                                            if expandedTurnHistoryTaskIds.contains(step.task_id) {
                                                expandedTurnHistoryTaskIds.remove(step.task_id)
                                            } else {
                                                expandedTurnHistoryTaskIds.insert(step.task_id)
                                            }
                                        },
                                        onToggleFixProposal: {
                                            // Read-only view: NEVER grants permissions or runs any step!
                                            Haptics.tapLight()
                                            if openFixProposalTaskIds.contains(step.task_id) {
                                                openFixProposalTaskIds.remove(step.task_id)
                                            } else {
                                                openFixProposalTaskIds.insert(step.task_id)
                                            }
                                        },
                                        onInspectTurn: { turn in
                                            Haptics.tapLight()
                                            inspectedTurnSelection = InspectedTurnSelection(
                                                stepNumber: step.step_number,
                                                stepTitle: step.title,
                                                stepTargetPaths: step.target_paths,
                                                turn: turn
                                            )
                                        },
                                        onOpenScopeReview: { scope in
                                            Haptics.tapLight()
                                            if scope.status == "suggested" && scope.approval_id.isEmpty {
                                                // Materialize legacy-report candidate(s) into a Pending DA3 request in 1 tap (zero typing!)
                                                store.requestScopeExpansion(
                                                    taskId: step.task_id,
                                                    addPaths: scope.proposed_add_paths,
                                                    reason: scope.failure_reason.isEmpty ? scope.reason : scope.failure_reason,
                                                    source: "legacy_report_proposal",
                                                    proposerLabel: scope.proposer_label,
                                                    summary: scope.summary,
                                                    evidenceExcerpt: scope.evidence_excerpt,
                                                    scoreBadge: scope.score_badge,
                                                    onSuccess: { _ in
                                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                                            if let updated = store.state.workflows.original_steps.first(where: { $0.task_id == step.task_id }),
                                                               let se = updated.scope_expansion {
                                                                reviewedScopeStep = ScopeReviewSheetItem(
                                                                    taskId: updated.task_id,
                                                                    stepTitle: updated.title,
                                                                    scope: se
                                                                )
                                                            }
                                                        }
                                                    }
                                                )
                                            } else {
                                                // Opening the bottom sheet is strictly read-only — NEVER auto-approves or runs!
                                                reviewedScopeStep = ScopeReviewSheetItem(
                                                    taskId: step.task_id,
                                                    stepTitle: step.title,
                                                    scope: scope
                                                )
                                            }
                                        },
                                        onRunRepairAfterScope: { scope in
                                            Haptics.tapLight()
                                            store.runRepairStepAfterScope(
                                                taskId: step.task_id,
                                                approvalId: scope.approval_id
                                            )
                                        },
                                        onOpenManualScopeRequest: {
                                            Haptics.tapLight()
                                            manualScopeTargetStep = step
                                        }
                                    )
                                    .id("orig_step_\(step.task_id)")
                                }
                            }
                        } else if wf.active_task_steps.isEmpty {
                            BridgeCard {
                                Text(wf.tasks.isEmpty ? "Không còn quy trình nào chờ xử lý" : "Chưa có quy trình nào đang mở")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                Text("Sang tab Tương tác, bật 'Lập kế hoạch: BẬT' và nhắn yêu cầu cho Codex để tạo quy trình tự động.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(BridgeTheme.textSecondary)
                            }
                        } else {
                            // Defensive fallback if talking to an older PC daemon without `original_steps`
                            VStack(spacing: 10) {
                                ForEach(wf.active_task_steps) { legacyStep in
                                    Button {
                                        Haptics.tapLight()
                                        inspectedLegacyStep = legacyStep
                                    } label: {
                                        WorkflowStepCardView(step: legacyStep)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(14)
                }
                .background(BridgeTheme.bgShell)
                .refreshable {
                    await store.forceFullRefresh()
                }
                .onAppear {
                    if !applyPendingFocusedStepIfNeeded(scrollProxy: scrollProxy) {
                        initializeDefaultExpandedStepIfNeeded(for: groupKey)
                    }
                }
                .onChange(of: groupKey) { newKey in
                    if !applyPendingFocusedStepIfNeeded(scrollProxy: scrollProxy) {
                        initializeDefaultExpandedStepIfNeeded(for: newKey)
                    }
                }
                .onChange(of: store.pendingFocusTaskSeq) { _ in
                    _ = applyPendingFocusedStepIfNeeded(scrollProxy: scrollProxy)
                }
                .onChange(of: wf.active_task_id) { _ in
                    _ = applyPendingFocusedStepIfNeeded(scrollProxy: scrollProxy)
                }
            }
        }
        .sheet(item: $inspectedTurnSelection) { sel in
            TurnReportSheetView(store: store, initialSelection: sel)
                .presentationDetents([.fraction(0.78), .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $inspectedLegacyStep) { step in
            StepInspectorSheetView(store: store, operationId: step.operation_id, initialStep: step)
                .presentationDetents([.fraction(0.76), .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $reviewedScopeStep) { item in
            ScopeExpansionReviewSheetView(
                store: store,
                item: item,
                onSwitchToWorkspacePicker: {
                    reviewedScopeStep = nil
                    if let targetStep = store.state.workflows.original_steps.first(where: { $0.task_id == item.taskId }) {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            manualScopeTargetStep = targetStep
                        }
                    }
                }
            )
            .presentationDetents([.fraction(0.88), .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $manualScopeTargetStep) { targetStep in
            ManualScopeRequestSheetView(store: store, step: targetStep) {
                manualScopeTargetStep = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    if let updated = store.state.workflows.original_steps.first(where: { $0.task_id == targetStep.task_id }),
                       let se = updated.scope_expansion, se.status == "pending" {
                        reviewedScopeStep = ScopeReviewSheetItem(
                            taskId: updated.task_id,
                            stepTitle: updated.title,
                            scope: se
                        )
                    }
                }
            }
            .presentationDetents([.fraction(0.85), .large])
            .presentationDragIndicator(.visible)
        }
        .alert(
            pendingConfirmedAction?.label ?? "Xác nhận thao tác",
            isPresented: Binding(
                get: { pendingConfirmedAction != nil },
                set: { if !$0 { pendingConfirmedAction = nil } }
            )
        ) {
            Button("Hủy", role: .cancel) {
                pendingConfirmedAction = nil
            }
            Button("Xác nhận") {
                if let act = pendingConfirmedAction {
                    pendingConfirmedAction = nil
                    executeBannerAction(act)
                }
            }
        } message: {
            Text(pendingConfirmedAction?.confirm_prompt ?? "")
        }
    }

    /// Prioritizes an explicitly tapped notification step or "Mở bước" target over `wf.attention_task_id`,
    /// both across workflow group switches and within the current group, and scrolls it into view.
    @discardableResult
    private func applyPendingFocusedStepIfNeeded(scrollProxy: ScrollViewProxy) -> Bool {
        let target = store.pendingFocusTaskId
        guard !target.isEmpty else { return false }
        guard wf.original_steps.contains(where: { $0.task_id == target }) else { return false }
        store.pendingFocusTaskId = ""
        let currentKey = "\(store.state.active_project_id)::\(wf.original_steps.first?.task_id ?? wf.active_task_id)"
        initializedGroupKey = currentKey
        expandedStepTaskIds = [target]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.easeInOut(duration: 0.24)) {
                scrollProxy.scrollTo("orig_step_\(target)", anchor: .top)
            }
        }
        return true
    }

    private func initializeDefaultExpandedStepIfNeeded(for groupKey: String) {
        guard groupKey != initializedGroupKey, !wf.original_steps.isEmpty else { return }
        initializedGroupKey = groupKey
        // Expand ONLY the attention step (or active step) initially, while keeping turn history collapsed by default!
        if !wf.attention_task_id.isEmpty {
            expandedStepTaskIds = [wf.attention_task_id]
        } else if !wf.active_task_id.isEmpty {
            expandedStepTaskIds = [wf.active_task_id]
        } else if let first = wf.original_steps.first {
            expandedStepTaskIds = [first.task_id]
        }
        expandedTurnHistoryTaskIds.removeAll()
        openFixProposalTaskIds.removeAll()
    }

    @ViewBuilder
    private func topWorkflowProgressCard(primaryBusy: Bool, isCancelling: Bool) -> some View {
        let displayTitle = !wf.workflow_group_title.isEmpty
            ? wf.workflow_group_title
            : (wf.active_task_title.isEmpty ? "Chưa có quy trình đang chọn" : wf.active_task_title)
        let ratio: CGFloat = wf.total_steps > 0
            ? min(1.0, max(0.0, CGFloat(wf.completed_steps) / CGFloat(wf.total_steps)))
            : 0.0

        BridgeCard(padding: 13) {
            // 1. Task / Group Selector Dropdown (only pending tasks appear in selector)
            Menu {
                if wf.tasks.isEmpty {
                    Text("Không còn quy trình nào chờ xử lý")
                } else {
                    ForEach(wf.tasks) { t in
                        Button {
                            store.dispatchCommand(
                                busyKey: "select_task",
                                action: "select_task",
                                payload: ["task_id": .string(t.task_id)]
                            )
                        } label: {
                            Text("\(t.task_id): \(t.title) (\(t.state_label))")
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(wf.active_task_id.isEmpty
                         ? (wf.tasks.isEmpty ? "Không còn quy trình nào chờ xử lý" : "Quy trình: Chưa chọn")
                         : "Quy trình: \(wf.active_task_id) — \(wf.active_task_title)")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(BridgeTheme.textMuted)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(BridgeTheme.bgSubtle)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                )
            }
            .disabled(primaryBusy || store.isActionBusy("select_task"))

            // 2. Group Title + Original-Step Progress (`X/Y bước đạt kiểm tra`) + Green Progress Bar
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(BridgeTheme.primaryBlueSoft)
                        .frame(width: 40, height: 40)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1)
                        )
                    Image(systemName: "square.3.layers.3d")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(BridgeTheme.primaryBlue)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(displayTitle)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Text("\(wf.completed_steps)/\(wf.total_steps) bước đạt kiểm tra")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(wf.completed_steps > 0 ? BridgeTheme.emerald : BridgeTheme.textSecondary)

                        Spacer(minLength: 4)

                        if !wf.active_task_state_label.isEmpty {
                            StatusPill(text: wf.active_task_state_label, tone: wf.active_task_state_tone)
                        }
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(BridgeTheme.bgSubtle)
                                .frame(height: 7)
                            Capsule()
                                .fill(BridgeTheme.emerald)
                                .frame(width: geo.size.width * ratio, height: 7)
                        }
                    }
                    .frame(height: 7)
                }
            }
            .padding(.top, 2)

            // 3. Execution Mode + Run / Pause / Cancel Controls (preserved 100%)
            HStack(spacing: 8) {
                Menu {
                    ForEach(executionModes, id: \.id) { mode in
                        Button {
                            store.dispatchCommand(
                                busyKey: "wf_mode",
                                action: "set_execution_mode",
                                payload: ["mode": .string(mode.id)]
                            )
                        } label: {
                            HStack {
                                Text(mode.label)
                                if wf.execution_mode == mode.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(wf.execution_mode_label)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(BridgeTheme.textPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(BridgeTheme.bgSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(BridgeTheme.borderStrong, lineWidth: 1)
                    )
                }
                .disabled(primaryBusy || store.isActionBusy("wf_mode"))

                Spacer(minLength: 2)

                if wf.is_paused {
                    BusyActionButton(
                        title: "▶ Tiếp tục",
                        style: .outline,
                        isBusy: store.isActionBusy("wf_resume")
                    ) {
                        store.dispatchCommand(busyKey: "wf_resume", action: "resume_orchestration")
                    }
                } else if primaryBusy && !isCancelling {
                    BusyActionButton(
                        title: "⏸ Tạm dừng",
                        style: .outline,
                        isBusy: store.isActionBusy("wf_pause")
                    ) {
                        store.dispatchCommand(busyKey: "wf_pause", action: "pause_orchestration")
                    }
                }

                BusyActionButton(
                    title: wf.run_button_label.isEmpty ? "▶ Chạy Bước" : wf.run_button_label,
                    busyTitle: wf.action_busy_label.isEmpty ? "Đang xử lý..." : wf.action_busy_label,
                    style: .primaryBlue,
                    isBusy: primaryBusy,
                    isEnabled: wf.can_run_primary && !primaryBusy
                ) {
                    store.dispatchCommand(
                        busyKey: "wf_run_primary",
                        action: "run_primary_step"
                    )
                }

                if primaryBusy || wf.is_paused || isCancelling {
                    BusyActionButton(
                        title: "⏹ Hủy",
                        busyTitle: "Đang hủy...",
                        style: .danger,
                        isBusy: isCancelling,
                        isEnabled: !isCancelling
                    ) {
                        store.cancelLocalAndRemote(
                            busyKey: "wf_run_primary",
                            remoteCancelAction: "cancel_orchestration"
                        )
                    }
                }
            }
        }
    }

    private func executeBannerAction(_ act: MobileBannerActionDto) {
        if let tab = act.navigate_tab, (0...4).contains(tab), act.command.isEmpty {
            store.selectedTab = tab
            return
        }
        guard !act.command.isEmpty else { return }
        store.dispatchCommand(
            busyKey: "wf_dyn_\(act.id)",
            action: act.command,
            payload: act.payload
        ) { _ in
            if let tab = act.navigate_tab, (0...4).contains(tab) {
                store.selectedTab = tab
            }
        }
    }

    private func mapBannerButtonStyle(_ style: String) -> BusyActionButton.StyleKind {
        switch style.lowercased() {
        case "success", "emerald", "green":
            return .emerald
        case "danger", "red":
            return .danger
        case "amber", "warning":
            return .amber
        case "secondary", "outline":
            return .outline
        default:
            return .primaryBlue
        }
    }

    @ViewBuilder
    private func serverDrivenBannerCard(_ banner: MobileBannerDto, primaryBusy: Bool) -> some View {
        let palette = BridgeTheme.toneColors(banner.tone)

        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 7) {
                Image(systemName: banner.icon.isEmpty ? "info.circle.fill" : banner.icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.fg)
                Text(banner.title.isEmpty ? "Trạng thái quy trình" : banner.title)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(palette.fg)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !banner.body.isEmpty {
                Text(banner.body)
                    .font(.system(size: 12.8, weight: .medium))
                    .foregroundStyle(BridgeTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !banner.actions.isEmpty {
                VStack(spacing: 7) {
                    ForEach(banner.actions) { act in
                        let busyKey = "wf_dyn_\(act.id)"
                        let isActBusy = store.isActionBusy(busyKey)
                        let allowWhilePrimaryBusy = (act.command == "cancel_orchestration" || act.command == "refresh_quotas" || act.command.isEmpty)
                        BusyActionButton(
                            title: act.label,
                            busyTitle: act.busy_label.isEmpty ? "Đang xử lý..." : act.busy_label,
                            style: mapBannerButtonStyle(act.style),
                            isBusy: isActBusy,
                            isEnabled: act.enabled && (!primaryBusy || allowWhilePrimaryBusy),
                            fullWidth: true
                        ) {
                            if let confirm = act.confirm_prompt, !confirm.isEmpty {
                                pendingConfirmedAction = act
                            } else {
                                executeBannerAction(act)
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.bg)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func contextualBannerCard(primaryBusy: Bool) -> some View {
        let kind = wf.banner_kind
        let isBlockedOrFailed = kind == "blocked-step" || kind == "failed-step" || kind == "permission-blocked" || kind == "failed"
        let isError = kind == "error" || isBlockedOrFailed
        let bg = isError ? BridgeTheme.dangerSoft : BridgeTheme.amberSoft
        let border = isError ? BridgeTheme.dangerBorder : BridgeTheme.amberBorder
        let fg = isError ? BridgeTheme.dangerRed : BridgeTheme.amber

        VStack(alignment: .leading, spacing: 10) {
            Text(wf.banner_text)
                .font(.system(size: 12.8, weight: .semibold))
                .foregroundStyle(fg)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if wf.can_fast_accept_verified {
                        BusyActionButton(
                            title: wf.fast_accept_has_unpassed_cases
                                ? "⚠ Chốt Đạt dù còn ca chưa đạt (DA3)"
                                : "✓ Chốt Đạt & Bỏ qua Sửa đổi",
                            busyTitle: "Đang chốt...",
                            style: wf.fast_accept_has_unpassed_cases ? .amber : .emerald,
                            isBusy: store.isActionBusy("wf_fast_accept"),
                            isEnabled: !primaryBusy
                        ) {
                            if wf.fast_accept_has_unpassed_cases {
                                pendingConfirmedAction = MobileBannerActionDto(
                                    id: "fast_accept_warn",
                                    label: "Chốt Đạt dù còn ca chưa đạt (DA3)",
                                    busy_label: "Đang chốt...",
                                    style: "warning",
                                    command: "fast_accept_verified",
                                    payload: ["task_id": .string(wf.active_task_id)],
                                    confirm_prompt: wf.fast_accept_warning_note.isEmpty
                                        ? "Vẫn còn ca kiểm thử chưa đạt. Nếu chấp nhận bằng quyền DA3, task sẽ hoàn tất có ngoại lệ và bỏ qua việc sửa ca lỗi."
                                        : wf.fast_accept_warning_note,
                                    navigate_tab: nil,
                                    enabled: true
                                )
                            } else {
                                store.dispatchCommand(
                                    busyKey: "wf_fast_accept",
                                    action: "fast_accept_verified",
                                    payload: ["task_id": .string(wf.active_task_id)]
                                )
                            }
                        }
                    }

                    if kind == "reassessment" {
                        BusyActionButton(
                            title: "Ghi nhận tái đánh giá",
                            style: .amber,
                            isBusy: store.isActionBusy("wf_reassess"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_reassess",
                                action: "reassess_task",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if kind == "write-approval" {
                        BusyActionButton(
                            title: "✓ Cấp quyền ghi cho Tác vụ",
                            style: .amber,
                            isBusy: store.isActionBusy("wf_grant_write"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_grant_write",
                                action: "approve_task_write",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if isBlockedOrFailed {
                        if wf.codex_connected_for_mediation {
                            BusyActionButton(
                                title: "🤖 Nhờ Codex Đánh giá & Chạy lại",
                                busyTitle: "Codex đang duyệt...",
                                style: .primaryBlue,
                                isBusy: store.isActionBusy("wf_codex_da2"),
                                isEnabled: !primaryBusy
                            ) {
                                store.dispatchCommand(
                                    busyKey: "wf_codex_da2",
                                    action: "resolve_via_codex",
                                    payload: ["task_id": .string(wf.active_task_id)]
                                )
                            }
                        }

                        BusyActionButton(
                            title: "✓ Cấp quyền & Chạy lại",
                            style: .amber,
                            isBusy: store.isActionBusy("wf_user_grant"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_user_grant",
                                action: "user_grant_and_rerun",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }

                        if wf.can_accept_existing_targets {
                            BusyActionButton(
                                title: "Giữ tệp hiện có -> Kiểm chứng",
                                style: .emerald,
                                isBusy: store.isActionBusy("wf_keep_existing"),
                                isEnabled: !primaryBusy
                            ) {
                                store.dispatchCommand(
                                    busyKey: "wf_keep_existing",
                                    action: "accept_existing_targets",
                                    payload: ["task_id": .string(wf.active_task_id)]
                                )
                            }
                        }

                        BusyActionButton(
                            title: "↻ Chạy lại bước",
                            style: .outline,
                            isBusy: store.isActionBusy("wf_retry"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_retry",
                                action: "retry_step",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if kind == "interrupted" {
                        BusyActionButton(
                            title: "Đưa lại vào hàng đợi",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("wf_requeue"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_requeue",
                                action: "requeue_interrupted",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if kind == "accept-tech" && !wf.tech_accepted {
                        BusyActionButton(
                            title: "✓ Ghi nhận Phê duyệt Kỹ thuật",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("wf_accept_tech"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_accept_tech",
                                action: "accept_task_tech",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if (wf.tech_accepted || kind == "accept-user") && !wf.user_accepted {
                        BusyActionButton(
                            title: "✓ Nghiệm thu Cuối (DA3)",
                            style: .emerald,
                            isBusy: store.isActionBusy("wf_accept_user"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_accept_user",
                                action: "accept_task_user",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }

                    if wf.can_vcp_commit {
                        BusyActionButton(
                            title: "🔒 Bảo toàn Mã (VCP Commit)",
                            busyTitle: "Đang VCP Commit...",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("wf_vcp_commit"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_vcp_commit",
                                action: "vcp_local_commit",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
                        }
                    }
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }
}

// MARK: - Single-Column Vertical Workflow Tree Row (`Bridge V2 Workflow Review Screen-iphone.png`)

struct OriginalStepVerticalRowView: View {
    @ObservedObject var store: MobileSyncStore
    let step: MobileOriginalStepDto
    let isExpanded: Bool
    let isTurnHistoryExpanded: Bool
    let isFixProposalOpen: Bool
    let isLastStep: Bool
    let onToggleExpand: () -> Void
    let onToggleTurnHistory: () -> Void
    let onToggleFixProposal: () -> Void
    let onInspectTurn: (MobileWorkflowTurnDto) -> Void
    let onOpenScopeReview: (MobileScopeExpansionDto) -> Void
    let onRunRepairAfterScope: (MobileScopeExpansionDto) -> Void
    let onOpenManualScopeRequest: () -> Void

    @State private var showSavedScopePaths: Bool = true
    @State private var showSavedNextStep: Bool = true

    private let roseBg = Color(red: 1.0, green: 0.945, blue: 0.953)
    private let roseBorder = Color(red: 0.992, green: 0.643, blue: 0.686)
    private let roseFg = Color(red: 0.745, green: 0.071, blue: 0.235)
    private let emeraldBg = Color(red: 0.941, green: 0.992, blue: 0.957)
    private let emeraldBorder = Color(red: 0.525, green: 0.937, blue: 0.675)
    private let emeraldFg = Color(red: 0.086, green: 0.396, blue: 0.204)

    private var railColor: Color {
        switch step.status_tone {
        case "green": return BridgeTheme.emerald
        case "amber": return BridgeTheme.amber
        case "red": return BridgeTheme.dangerRed
        case "blue": return BridgeTheme.primaryBlue
        default: return BridgeTheme.borderStrong
        }
    }

    private var cardBorderColor: Color {
        if let se = step.scope_expansion {
            if se.status == "pending" || se.status == "suggested" { return BridgeTheme.amberBorder }
            if se.status == "approved" { return emeraldBorder }
        }
        if step.needs_attention || step.needs_reverify {
            return BridgeTheme.amberBorder
        }
        if isExpanded {
            return BridgeTheme.primaryBlueBorder
        }
        return BridgeTheme.borderSubtle
    }

    private var latestTurnForReport: MobileWorkflowTurnDto? {
        if !step.latest_turn_id.isEmpty,
           let matched = step.turns.first(where: { $0.turn_id == step.latest_turn_id }) {
            return matched
        }
        return step.turns.last
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Left Vertical Timeline Rail + Status Node Circle
            VStack(spacing: 0) {
                ZStack {
                    if step.counts_as_passed {
                        Circle()
                            .fill(BridgeTheme.emerald)
                            .frame(width: 18, height: 18)
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                    } else if step.needs_attention || step.needs_reverify {
                        Circle()
                            .fill(BridgeTheme.amberSoft)
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle().stroke(BridgeTheme.amber, lineWidth: 2.5)
                            )
                    } else if step.status_kind == "running" || step.status_kind == "turn_finished" {
                        Circle()
                            .fill(BridgeTheme.primaryBlueSoft)
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle().stroke(BridgeTheme.primaryBlue, lineWidth: 2.5)
                            )
                    } else {
                        Circle()
                            .fill(BridgeTheme.bgSurface)
                            .frame(width: 16, height: 16)
                            .overlay(
                                Circle().stroke(BridgeTheme.borderStrong, lineWidth: 2)
                            )
                    }
                }
                .padding(.top, 18)

                if !isLastStep {
                    Rectangle()
                        .fill(step.counts_as_passed ? BridgeTheme.emerald.opacity(0.55) : BridgeTheme.borderStrong)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 20)

            // Right Step Card (Expands inline with wrapped title + wrapped status + collapsed-by-default turn history!)
            VStack(alignment: .leading, spacing: 10) {
                // Header Row (Step Number + Wrapping Step Title + Wrapping Status Badge + Expand Chevron)
                Button(action: onToggleExpand) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .top, spacing: 9) {
                            let badgePalette = BridgeTheme.toneColors(step.status_tone)
                            Text("\(step.step_number)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(badgePalette.fg)
                                .frame(width: 27, height: 27)
                                .background(badgePalette.bg)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(badgePalette.border, lineWidth: 1))

                            // Multi-line wrapping step title (never clips or forces 1 line when narrow!)
                            Text(step.title)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)

                            Spacer(minLength: 4)

                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(BridgeTheme.textMuted)
                                .padding(.top, 6)
                        }

                        // Wrapping status row (`Đạt kiểm tra`, `Cần bạn xử lý`, `Cần kiểm tra lại`, `Đã nghiệm thu`, `Lượt đã hoàn tất`, `Đang chờ`)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                WrappingStepStatusBadge(label: step.status_label, tone: step.status_tone)
                                if step.activity_count > 0 {
                                    Text("\(step.activity_count) lượt hoạt động")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(BridgeTheme.textMuted)
                                }
                                Spacer(minLength: 0)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                WrappingStepStatusBadge(label: step.status_label, tone: step.status_tone)
                                if step.activity_count > 0 {
                                    Text("\(step.activity_count) lượt hoạt động")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(BridgeTheme.textMuted)
                                }
                            }
                        }
                        .padding(.leading, 36)
                    }
                }
                .buttonStyle(.plain)

                // Inline Expanded Step Details (`Bridge V2 Workflow Review Screen-iphone.png` + Mobile Scope Expansion Reference)
                if isExpanded {
                    Divider().overlay(BridgeTheme.borderSubtle)

                    // 0. Flowcard Scope Expansion Card (3-State Flow: 1. Xem lỗi -> 2. Duyệt tệp có sẵn -> 3. Chạy bước sửa)
                    let flowcardErr = store.scopeFlowcardErrors[step.task_id] ?? ""
                    if let se = step.scope_expansion, (se.status == "pending" || se.status == "suggested") {
                        let propCount = max(1, se.proposed_add_paths.count)
                        let primaryCtaTitle = (se.selection_mode == "choose_candidates" && se.candidate_paths.count > 1)
                            ? "Xem và chọn tệp (\(se.candidate_paths.count) ứng viên)"
                            : "Xem và duyệt \(propCount) tệp"
                        let evRefLines: [String] = !se.evidence_refs.isEmpty
                            ? se.evidence_refs.map { $0.display_label }
                            : se.proposed_add_paths

                        VStack(alignment: .leading, spacing: 10) {
                            // Status Pill: "⚠️ Chờ duyệt thêm 1 tệp" + score badge
                            HStack(alignment: .center, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(BridgeTheme.amber)
                                Text(se.status_label)
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(Color(red: 0.45, green: 0.24, blue: 0.04))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 4)
                                if !se.score_badge.isEmpty {
                                    Text(se.score_badge)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(Color(red: 0.45, green: 0.24, blue: 0.04))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.white)
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(BridgeTheme.amberBorder, lineWidth: 1))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(BridgeTheme.amberSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(BridgeTheme.amberBorder, lineWidth: 1)
                            )

                            // Positive result line (green checkmark)
                            if !se.passed_summary.isEmpty {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(BridgeTheme.emerald)
                                        .padding(.top, 1)
                                    Text(se.passed_summary)
                                        .font(.system(size: 12.8, weight: .semibold))
                                        .foregroundStyle(emeraldFg)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }

                            // Failure cause line (WARNING triangle icon — strictly NOT a green checkmark!)
                            if !se.failure_reason.isEmpty {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(BridgeTheme.amber)
                                        .padding(.top, 1)
                                    Text(se.failure_reason)
                                        .font(.system(size: 12.8, weight: .semibold))
                                        .foregroundStyle(Color(red: 0.49, green: 0.18, blue: 0.07))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            } else if !se.summary.isEmpty {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundStyle(BridgeTheme.amber)
                                        .padding(.top, 1)
                                    Text(se.summary)
                                        .font(.system(size: 12.8, weight: .semibold))
                                        .foregroundStyle(BridgeTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }

                            // Proposed file + evidence line number (`src/main/ipc/renderProjectVideo.test.ts · dòng 3433`)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Tệp đề nghị bổ sung")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(BridgeTheme.textMuted)
                                ForEach(evRefLines, id: \.self) { refLine in
                                    HStack(alignment: .top, spacing: 6) {
                                        Image(systemName: "doc.badge.plus")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(BridgeTheme.primaryBlue)
                                            .padding(.top, 2)
                                        Text(refLine)
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                if !se.proposer_label.isEmpty {
                                    Text(se.proposer_label)
                                        .font(.system(size: 11))
                                        .foregroundStyle(BridgeTheme.textMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(BridgeTheme.bgShell)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                            )

                            if !flowcardErr.isEmpty {
                                Text(flowcardErr)
                                    .font(.system(size: 11.8, weight: .semibold))
                                    .foregroundStyle(roseFg)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(roseBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(roseBorder, lineWidth: 1))
                            }

                            VStack(spacing: 8) {
                                Button {
                                    onOpenScopeReview(se)
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 13.5, weight: .bold))
                                        Text(primaryCtaTitle)
                                            .font(.system(size: 13.8, weight: .bold))
                                            .fixedSize(horizontal: false, vertical: true)
                                            .multilineTextAlignment(.center)
                                    }
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11.5)
                                    .padding(.horizontal, 10)
                                    .background(BridgeTheme.primaryBlue)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)

                                if let latestTurn = latestTurnForReport {
                                    Button {
                                        onInspectTurn(latestTurn)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "doc.text.magnifyingglass")
                                                .font(.system(size: 12.5, weight: .semibold))
                                            Text("Xem báo cáo Carbon")
                                                .font(.system(size: 13, weight: .semibold))
                                        }
                                        .foregroundStyle(BridgeTheme.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9.5)
                                        .background(Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(BridgeTheme.borderStrong, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(BridgeTheme.amberBorder, lineWidth: 1.4)
                        )
                    } else if let se = step.scope_expansion, se.status == "approved" {
                        let repairBusy = store.isActionBusy("scope_run_\(step.task_id)") || store.state.workflows.action_busy
                        VStack(alignment: .leading, spacing: 10) {
                            // Green Saved Header: "✓ Đã lưu phạm vi · 2 tệp"
                            HStack(alignment: .center, spacing: 7) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(emeraldFg)
                                Text(se.status_label)
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(emeraldFg)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(emeraldBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(emeraldBorder, lineWidth: 1)
                            )

                            // List BOTH / ALL saved files directly right on the flowcard
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(se.current_paths, id: \.self) { p in
                                    HStack(alignment: .top, spacing: 7) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(BridgeTheme.primaryBlue)
                                            .padding(.top, 2)
                                        Text(p)
                                            .font(.system(size: 12.2, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(BridgeTheme.bgShell)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                                    )
                                }
                            }

                            Text("Sẵn sàng chạy bước sửa (1 lượt: Neon → Carbon → Codex)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(BridgeTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)

                            if !flowcardErr.isEmpty {
                                Text(flowcardErr)
                                    .font(.system(size: 11.8, weight: .semibold))
                                    .foregroundStyle(roseFg)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(roseBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(roseBorder, lineWidth: 1))
                            }

                            BusyActionButton(
                                title: "Chạy bước sửa",
                                busyTitle: "Đang khởi chạy bước sửa...",
                                style: .primaryBlue,
                                isBusy: repairBusy,
                                isEnabled: se.can_run_repair_step && !repairBusy,
                                fullWidth: true
                            ) {
                                onRunRepairAfterScope(se)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(emeraldBorder, lineWidth: 1.4)
                        )
                    } else if let se = step.scope_expansion, se.status == "rejected" {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("✕ \(se.status_label)")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Color(red: 0.45, green: 0.24, blue: 0.04))
                            Text(se.decision_note.isEmpty ? "Đã giữ nguyên phạm vi cũ. Bước vẫn đang dừng chờ bạn xử lý." : se.decision_note)
                                .font(.system(size: 12))
                                .foregroundStyle(BridgeTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BridgeTheme.amberSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BridgeTheme.amberBorder, lineWidth: 1))
                    }

                    // Workspace File Picker trigger on flowcard (when no pending/suggested scope request & idle)
                    if !store.state.workflows.action_busy && (step.scope_expansion == nil || (step.scope_expansion?.status != "pending" && step.scope_expansion?.status != "suggested")) {
                        Button(action: onOpenManualScopeRequest) {
                            HStack(spacing: 6) {
                                Image(systemName: "folder.badge.plus")
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text("Chọn thêm tệp trong workspace (DA3)")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundStyle(BridgeTheme.primaryBlue)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .padding(.horizontal, 8)
                            .background(BridgeTheme.primaryBlueSoft.opacity(0.6))
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // 1. Colored Result / Issue Callout Box (`Kết quả`, `Ảnh hưởng`, `Việc cần làm`, + `Lịch sử nghiệm thu` if `Cần kiểm tra lại`)
                    let issueTone = step.needs_attention ? "red" : step.status_tone
                    let boxPalette = BridgeTheme.toneColors(issueTone)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: step.needs_attention ? "exclamationmark.triangle.fill"
                                  : step.needs_reverify ? "arrow.triangle.2.circlepath.circle.fill"
                                  : step.counts_as_passed ? "checkmark.seal.fill"
                                  : "info.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(boxPalette.fg)
                                .padding(.top, 1)

                            Text(step.issue_headline)
                                .font(.system(size: 13.2, weight: .bold))
                                .foregroundStyle(boxPalette.fg)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if !step.issue_detail.isEmpty {
                            Text(step.issue_detail)
                                .font(.system(size: 12.5))
                                .foregroundStyle(BridgeTheme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if !step.impact_summary.isEmpty {
                            Text("Ảnh hưởng: \(step.impact_summary)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(BridgeTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if !step.prior_acceptance_note.isEmpty {
                            Text(step.prior_acceptance_note)
                                .font(.system(size: 11.8, weight: .semibold))
                                .foregroundStyle(BridgeTheme.primaryBlue)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if !step.action_needed.isEmpty {
                            Text("Việc cần làm: \(step.action_needed)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(boxPalette.fg)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(boxPalette.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(boxPalette.border, lineWidth: 1)
                    )

                    // 2. "Xem đề nghị sửa" Button — ONLY shown when `step.has_fix_proposal` is true!
                    // Viewing is 100% read-only: NEVER grants permissions and NEVER executes a step!
                    if step.has_fix_proposal && !step.fix_proposal_text.isEmpty {
                        Button(action: onToggleFixProposal) {
                            HStack(spacing: 7) {
                                Image(systemName: "link")
                                    .font(.system(size: 12.5, weight: .bold))
                                Text(isFixProposalOpen ? "Ẩn đề nghị sửa" : "Xem đề nghị sửa")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(BridgeTheme.primaryBlue)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        if isFixProposalOpen {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Đề nghị sửa (Chỉ đọc — thao tác xem không cấp quyền hay tự chạy bước):")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(BridgeTheme.primaryBlue)
                                    .fixedSize(horizontal: false, vertical: true)

                                Style3BFormattedDocumentView(
                                    store: store,
                                    documentId: "fix_prop_\(step.task_id)",
                                    rawText: step.fix_proposal_text,
                                    isError: false
                                )
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(BridgeTheme.primaryBlueSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1)
                            )
                        }
                    }

                    // 3. Actor · Timestamp + "Mở báo cáo" for the step's diagnostic/latest turn
                    HStack(spacing: 6) {
                        Image(systemName: "person")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(BridgeTheme.textSecondary)

                        Text(step.turns.isEmpty
                             ? "Phụ trách: \(step.latest_actor) · Chưa có lượt chạy"
                             : "\(step.latest_actor) · Có kết quả lúc \(step.latest_time_label)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(BridgeTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        if let latestTurn = latestTurnForReport {
                            Button {
                                onInspectTurn(latestTurn)
                            } label: {
                                Text("Mở báo cáo")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(BridgeTheme.primaryBlue)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(BridgeTheme.primaryBlueSoft)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 4. Quick focus button if user wants to switch active orchestration control to this step
                    if store.state.workflows.active_task_id != step.task_id {
                        Button {
                            store.dispatchCommand(
                                busyKey: "select_task_\(step.task_id)",
                                action: "select_task",
                                payload: ["task_id": .string(step.task_id)]
                            )
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "scope")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text("Chọn bước này làm tác vụ điều khiển trên PC")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(BridgeTheme.primaryBlue)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.state.workflows.action_busy)
                    }

                    // 5. Collapsed-by-default Turn History (`Xem N lượt hoạt động ▾`)
                    if !step.turns.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Button(action: onToggleTurnHistory) {
                                HStack(spacing: 8) {
                                    Image(systemName: "list.bullet")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                    Text(isTurnHistoryExpanded
                                         ? "Ẩn \(step.turns.count) lượt hoạt động"
                                         : "Xem \(step.turns.count) lượt hoạt động")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(BridgeTheme.textPrimary)
                                    Spacer()
                                    Image(systemName: isTurnHistoryExpanded ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(BridgeTheme.textMuted)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 9)
                                .background(BridgeTheme.bgSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)

                            if isTurnHistoryExpanded {
                                VStack(spacing: 7) {
                                    ForEach(step.turns) { turn in
                                        Button {
                                            onInspectTurn(turn)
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
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BridgeTheme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(cardBorderColor, lineWidth: (step.needs_attention || step.needs_reverify || isExpanded) ? 1.4 : 1)
            )
            .padding(.bottom, 10)
        }
    }
}

struct WrappingStepStatusBadge: View {
    let label: String
    let tone: String

    private var iconName: String {
        switch tone.lowercased() {
        case "green": return "checkmark.circle.fill"
        case "amber": return "exclamationmark.triangle.fill"
        case "red": return "xmark.octagon.fill"
        case "blue": return "gearshape.2.fill"
        default: return "clock"
        }
    }

    var body: some View {
        let c = BridgeTheme.toneColors(tone)
        HStack(spacing: 5) {
            Image(systemName: iconName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(c.fg)
            Text(label)
                .font(.system(size: 11.8, weight: .bold))
                .foregroundStyle(c.fg)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(c.bg)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(c.border, lineWidth: 1)
        )
    }
}

struct TurnHistoryRowCard: View {
    let turn: MobileWorkflowTurnDto

    private var iconName: String {
        switch turn.outcome_tone.lowercased() {
        case "green": return "checkmark.circle.fill"
        case "red": return "xmark.circle.fill"
        case "amber": return "exclamationmark.circle.fill"
        case "blue": return "play.circle.fill"
        default: return "minus.circle"
        }
    }

    var body: some View {
        let palette = BridgeTheme.toneColors(turn.outcome_tone)

        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: iconName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.fg)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(turn.time_label) · \(turn.action_label)")
                        .font(.system(size: 12.8, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(turn.operation_id.isEmpty
                         ? turn.slot_name
                         : "\(turn.slot_name) · \(turn.operation_id)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(BridgeTheme.textMuted)
                }

                Spacer(minLength: 4)

                StatusPill(text: turn.outcome_label, tone: turn.outcome_tone)
            }

            if !turn.headline.isEmpty {
                Text(turn.headline)
                    .font(.system(size: 11.8))
                    .foregroundStyle(BridgeTheme.textSecondary)
                    .lineLimit(2)
                    .padding(.leading, 20)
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

// MARK: - Turn Report Bottom Sheet (Opens Exact Report & Exact Recorded Timestamp of Old or New Turn)

struct TurnReportSheetView: View {
    @ObservedObject var store: MobileSyncStore
    let initialSelection: WorkflowsView.InspectedTurnSelection
    @Environment(\.dismiss) private var dismiss
    @State private var showViReport: Bool = true
    @State private var showTechDetails: Bool = false
    @State private var fullPromptOverride: String? = nil
    @State private var loadingFullPrompt: Bool = false

    private var liveTurn: MobileWorkflowTurnDto {
        if let step = store.state.workflows.original_steps.first(where: { $0.task_id == initialSelection.turn.task_id }),
           let matched = step.turns.first(where: { $0.turn_id == initialSelection.turn.turn_id }) {
            return matched
        }
        return initialSelection.turn
    }

    private var effectivePromptText: String {
        fullPromptOverride ?? liveTurn.prompt_text
    }

    var body: some View {
        let turn = liveTurn
        let translateKey = turn.evidence_key
        let translating = turn.is_translating || (!translateKey.isEmpty && store.isActionBusy("tr_turn_\(turn.turn_id)"))

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // 1. Turn Timestamp & Outcome Summary Card
                    BridgeCard {
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Bước \(initialSelection.stepNumber): \(initialSelection.stepTitle)")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(BridgeTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(turn.action_label)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                            }
                            Spacer()
                            WrappingStepStatusBadge(label: turn.outcome_label, tone: turn.outcome_tone)
                        }

                        Divider().overlay(BridgeTheme.borderSubtle)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Đặc vụ thực hiện: \(turn.slot_name)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.textPrimary)

                            if !turn.started_time_label.isEmpty && turn.started_time_label != turn.ended_time_label {
                                Text("Thực thi lúc: \(turn.started_time_label) · Kết quả lúc: \(turn.ended_time_label)")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(BridgeTheme.textSecondary)
                            } else {
                                Text("Thời gian ghi nhận: \(turn.time_label)")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(BridgeTheme.textSecondary)
                            }

                            if !turn.operation_id.isEmpty {
                                Text("Mã lượt: \(turn.operation_id) · Lần chạy #\(turn.attempt_index)")
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(BridgeTheme.textMuted)
                            }
                        }
                    }

                    // 2. Exact Turn Report (or Honest Missing-Data Notice — NEVER substitutes a newer turn's report!)
                    BridgeCard {
                        HStack {
                            Text(turn.has_report ? "Báo cáo của lượt này" : "Tình trạng dữ liệu báo cáo")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)

                            Spacer()

                            if turn.has_report && !turn.report_text.isEmpty {
                                if !translateKey.isEmpty {
                                    Button {
                                        if !turn.translated_report_vi.isEmpty {
                                            showViReport.toggle()
                                        } else {
                                            showViReport = true
                                            store.dispatchCommand(
                                                busyKey: "tr_turn_\(turn.turn_id)",
                                                action: "translate_text",
                                                payload: [
                                                    "source_key": .string(translateKey),
                                                    "text": .string(turn.report_text)
                                                ]
                                            )
                                        }
                                    } label: {
                                        Label(
                                            translating
                                                ? "Đang dịch..."
                                                : (!turn.translated_report_vi.isEmpty && showViReport ? "Bản gốc" : "Dịch TV"),
                                            systemImage: "globe"
                                        )
                                        .font(.system(size: 11.5, weight: .semibold))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(translating)
                                }

                                Button {
                                    let txt = (!turn.translated_report_vi.isEmpty && showViReport)
                                        ? turn.translated_report_vi
                                        : turn.report_text
                                    store.copyToClipboard(txt)
                                } label: {
                                    Label("Chép", systemImage: "doc.on.doc")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        if !turn.translation_error.isEmpty && turn.translated_report_vi.isEmpty && !translating {
                            Text("⚠️ Lỗi dịch TV: \(turn.translation_error)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(BridgeTheme.dangerRed)
                        }

                        if !turn.has_report {
                            Text(turn.missing_report_note.isEmpty
                                 ? "Không có dữ liệu báo cáo riêng cho lượt lịch sử này."
                                 : turn.missing_report_note)
                                .font(.system(size: 12.8, weight: .medium))
                                .foregroundStyle(BridgeTheme.amber)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(BridgeTheme.amberSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            let repDisplay = (!turn.translated_report_vi.isEmpty && showViReport)
                                ? turn.translated_report_vi
                                : turn.report_text
                            Style3BFormattedDocumentView(
                                store: store,
                                documentId: "turn_rep_\(turn.turn_id)_\(showViReport ? "vi" : "raw")",
                                rawText: repDisplay,
                                isError: turn.outcome_tone == "red"
                            )
                        }
                    }

                    // 3. Collapsible Technical Details (Routing, Target Files, Sent Technical Prompt)
                    BridgeCard {
                        DisclosureGroup(isExpanded: $showTechDetails) {
                            VStack(alignment: .leading, spacing: 8) {
                                if !turn.routing_badge.isEmpty {
                                    Text("Điều phối: \(turn.routing_badge)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(BridgeTheme.primaryBlue)
                                }
                                if !initialSelection.stepTargetPaths.isEmpty {
                                    Text("Tệp mục tiêu: \(initialSelection.stepTargetPaths.joined(separator: ", "))")
                                        .font(.system(size: 11.8, design: .monospaced))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                }
                                if !effectivePromptText.isEmpty {
                                    BusyActionButton(
                                        title: "📋 Chép Prompt kỹ thuật",
                                        busyTitle: "Đang tải đủ Prompt...",
                                        style: .outline,
                                        isBusy: loadingFullPrompt,
                                        fullWidth: true
                                    ) {
                                        if turn.prompt_truncated && fullPromptOverride == nil && !turn.operation_id.isEmpty {
                                            fetchFullPromptIfNeeded(operationId: turn.operation_id, andCopy: true)
                                        } else {
                                            store.copyToClipboard(effectivePromptText)
                                        }
                                    }

                                    Text(effectivePromptText)
                                        .font(.system(size: 11.2, design: .monospaced))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                        .textSelection(.enabled)
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            Text("Chi tiết kỹ thuật (Tệp, Model, Prompt)")
                                .font(.system(size: 12.8, weight: .semibold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                        }
                        .onChange(of: showTechDetails) { expanded in
                            if expanded && turn.prompt_truncated && fullPromptOverride == nil && !turn.operation_id.isEmpty {
                                fetchFullPromptIfNeeded(operationId: turn.operation_id, andCopy: false)
                            }
                        }

                        if turn.can_retry && !store.state.workflows.action_busy && !turn.operation_id.isEmpty {
                            BusyActionButton(
                                title: "↻ Chạy lại bước này",
                                style: .primaryBlue,
                                isBusy: store.isActionBusy("retry_\(turn.operation_id)"),
                                fullWidth: true
                            ) {
                                store.dispatchCommand(
                                    busyKey: "retry_\(turn.operation_id)",
                                    action: "retry_step",
                                    payload: ["operation_id": .string(turn.operation_id)]
                                )
                                dismiss()
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgShell)
            .navigationTitle("\(turn.time_label) · \(turn.action_label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                }
            }
        }
    }

    private func fetchFullPromptIfNeeded(operationId: String, andCopy: Bool) {
        guard !loadingFullPrompt else { return }
        loadingFullPrompt = true
        store.dispatchCommand(
            busyKey: "full_prompt_\(operationId)",
            action: "read_artifact_detail",
            payload: ["artifact_id": .string("prompt:\(operationId)")]
        ) { resp in
            loadingFullPrompt = false
            if let full = resp.resolvedArtifactContentMd, !full.isEmpty {
                fullPromptOverride = full
                if andCopy {
                    store.copyToClipboard(full)
                }
            } else if andCopy {
                store.copyToClipboard(effectivePromptText)
            }
        }
    }
}

// MARK: - Legacy Fallback Views (Preserved for backward compatibility)

struct WorkflowStepCardView: View {
    let step: MobileWorkflowStepDto

    var body: some View {
        BridgeCard(padding: 13) {
            HStack {
                Text("\(step.sequence_order). \(step.kind_label) · \(step.slot_name)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(BridgeTheme.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(BridgeTheme.textMuted)
            }

            HStack(spacing: 8) {
                Text("\(step.complexity) · \(step.effort.isEmpty ? "native" : step.effort)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(BridgeTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(BridgeTheme.bgSubtle)
                    .clipShape(Capsule())

                StatusPill(text: step.state_label, tone: step.state_tone)
            }

            if !step.objective_summary.isEmpty {
                Text(step.objective_summary)
                    .font(.system(size: 12.5))
                    .foregroundStyle(BridgeTheme.textSecondary)
                    .lineLimit(2)
            }
        }
    }
}

struct StepInspectorSheetView: View {
    @ObservedObject var store: MobileSyncStore
    let operationId: String
    let initialStep: MobileWorkflowStepDto
    @Environment(\.dismiss) private var dismiss
    @State private var showPrompt: Bool = false
    @State private var showViEvidence: Bool = true
    @State private var fullPromptOverride: String? = nil
    @State private var loadingFullPrompt: Bool = false

    private var step: MobileWorkflowStepDto {
        store.state.workflows.active_task_steps.first(where: { $0.operation_id == operationId }) ?? initialStep
    }

    private var effectivePromptText: String {
        fullPromptOverride ?? step.prompt_text
    }

    var body: some View {
        let translateKey = step.evidence_key
        let translating = step.is_translating || store.isActionBusy("tr_op_\(step.operation_id)")

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Nhiệm vụ bước này:")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(BridgeTheme.primaryBlue)
                        Text(step.objective_summary.isEmpty ? "Thực thi theo phạm vi mục tiêu đã duyệt." : step.objective_summary)
                            .font(.system(size: 13))
                            .foregroundStyle(BridgeTheme.textPrimary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BridgeTheme.primaryBlueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1)
                    )

                    BridgeCard {
                        HStack {
                            Text("Bằng chứng / Kết quả")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                            Spacer()
                            if !step.evidence_text.isEmpty {
                                Button {
                                    if !step.translated_evidence_vi.isEmpty {
                                        showViEvidence.toggle()
                                    } else {
                                        showViEvidence = true
                                        store.dispatchCommand(
                                            busyKey: "tr_op_\(step.operation_id)",
                                            action: "translate_text",
                                            payload: [
                                                "source_key": .string(translateKey),
                                                "text": .string(step.evidence_text)
                                            ]
                                        )
                                    }
                                } label: {
                                    Label(
                                        translating
                                            ? "Đang dịch..."
                                            : (!step.translated_evidence_vi.isEmpty && showViEvidence ? "Bản gốc" : "Dịch TV"),
                                        systemImage: "globe"
                                    )
                                    .font(.system(size: 11.5, weight: .semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(translating)

                                Button {
                                    let txt = (!step.translated_evidence_vi.isEmpty && showViEvidence)
                                        ? step.translated_evidence_vi
                                        : step.evidence_text
                                    store.copyToClipboard(txt)
                                } label: {
                                    Label("Chép", systemImage: "doc.on.doc")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        let evDisplay = (!step.translated_evidence_vi.isEmpty && showViEvidence)
                            ? step.translated_evidence_vi
                            : step.evidence_text
                        if evDisplay.isEmpty {
                            Text("Chưa có bằng chứng ghi nhận cho bước này.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(BridgeTheme.textSecondary)
                        } else {
                            Style3BFormattedDocumentView(
                                store: store,
                                documentId: "step_ev_\(step.operation_id)_\(showViEvidence ? "vi" : "raw")",
                                rawText: evDisplay,
                                isError: step.state == "failed"
                            )
                        }
                    }

                    BridgeCard {
                        if !effectivePromptText.isEmpty {
                            DisclosureGroup(isExpanded: $showPrompt) {
                                Text(effectivePromptText)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(BridgeTheme.textSecondary)
                                    .padding(.top, 6)
                                    .textSelection(.enabled)
                            } label: {
                                Text("Xem Prompt kỹ thuật đã gửi")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                            }
                            .onChange(of: showPrompt) { expanded in
                                if expanded && step.prompt_truncated && fullPromptOverride == nil {
                                    fetchFullPromptIfNeeded(andCopy: false)
                                }
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgShell)
            .navigationTitle("Bước \(step.sequence_order): \(step.kind_label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                }
            }
        }
    }

    private func fetchFullPromptIfNeeded(andCopy: Bool) {
        guard !loadingFullPrompt else { return }
        loadingFullPrompt = true
        store.dispatchCommand(
            busyKey: "full_prompt_\(step.operation_id)",
            action: "read_artifact_detail",
            payload: ["artifact_id": .string("prompt:\(step.operation_id)")]
        ) { resp in
            loadingFullPrompt = false
            if let full = resp.resolvedArtifactContentMd, !full.isEmpty {
                fullPromptOverride = full
                if andCopy {
                    store.copyToClipboard(full)
                }
            } else if andCopy {
                store.copyToClipboard(effectivePromptText)
            }
        }
    }
}

// MARK: - Scope Expansion DA3 Review Bottom Sheet (Panel 2: Duyệt tệp có sẵn + Multi-Candidate + Live Drift Refresh)

struct ScopeExpansionReviewSheetView: View {
    @ObservedObject var store: MobileSyncStore
    let item: WorkflowsView.ScopeReviewSheetItem
    var onSwitchToWorkspacePicker: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var detailsExpanded: Bool = false
    @State private var inlineError: String = ""
    @State private var selectedPaths: [String] = []
    @State private var frozenBasePaths: [String] = []
    @State private var driftDetected: Bool = false
    @State private var initialized: Bool = false

    private var liveScope: MobileScopeExpansionDto {
        store.state.workflows.original_steps
            .first(where: { $0.task_id == item.taskId })?
            .scope_expansion ?? item.scope
    }

    private var candidateList: [String] {
        let se = liveScope
        return !se.candidate_paths.isEmpty ? se.candidate_paths : se.proposed_add_paths
    }

    private var dynamicAfterPaths: [String] {
        var out = liveScope.current_paths
        for p in selectedPaths {
            if !out.contains(where: { $0.caseInsensitiveCompare(p) == .orderedSame }) {
                out.append(p)
            }
        }
        return out
    }

    private var isBusy: Bool {
        store.isActionBusy("scope_dec_\(liveScope.approval_id)")
    }

    private let roseBg = Color(red: 1.0, green: 0.945, blue: 0.953)
    private let roseBorder = Color(red: 0.992, green: 0.643, blue: 0.686)
    private let roseFg = Color(red: 0.745, green: 0.071, blue: 0.235)
    private let greenPillBg = Color(red: 0.863, green: 0.988, blue: 0.906)
    private let greenPillBorder = Color(red: 0.525, green: 0.937, blue: 0.675)
    private let greenPillFg = Color(red: 0.086, green: 0.396, blue: 0.204)

    var body: some View {
        let se = liveScope
        let cands = candidateList
        let selCount = selectedPaths.count
        let afterCount = dynamicAfterPaths.count

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Header: "Thêm N tệp vào phạm vi" + source & score badge
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .top, spacing: 8) {
                            Text("Thêm \(max(1, selCount)) tệp vào phạm vi")
                                .font(.system(size: 17.5, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            if !se.score_badge.isEmpty {
                                Text(se.score_badge)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Color(red: 0.45, green: 0.24, blue: 0.04))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(BridgeTheme.amberSoft)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(BridgeTheme.amberBorder, lineWidth: 1))
                            }
                        }

                        Label(
                            se.source_label.isEmpty ? "Người đề nghị: \(se.proposer_label)" : se.source_label,
                            systemImage: "doc.text.magnifyingglass"
                        )
                        .font(.system(size: 12.2, weight: .medium))
                        .foregroundStyle(BridgeTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    // Pre-selected Proposed File(s) / Clickable Multi-Candidate Chips (`Tệp đề nghị` + `Phạm vi: M → N tệp`)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(cands.count > 1 ? "Tệp đề nghị (chạm để chọn)" : "Tệp đề nghị")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                            Spacer()
                            Text("Phạm vi: \(se.current_paths.count) → \(afterCount) tệp")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(BridgeTheme.primaryBlue)
                        }

                        ForEach(cands, id: \.self) { path in
                            let isSelected = selectedPaths.contains(where: { $0.caseInsensitiveCompare(path) == .orderedSame })
                            let lineHint = se.evidence_refs
                                .first(where: { $0.path.caseInsensitiveCompare(path) == .orderedSame })
                                .flatMap { $0.line.map { "Bằng chứng tại dòng \($0)" } }

                            Button {
                                guard !isBusy else { return }
                                Haptics.tapLight()
                                if isSelected {
                                    selectedPaths.removeAll(where: { $0.caseInsensitiveCompare(path) == .orderedSame })
                                } else {
                                    selectedPaths.append(path)
                                }
                            } label: {
                                HStack(alignment: .center, spacing: 9) {
                                    Image(systemName: "doc.text")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(isSelected ? BridgeTheme.primaryBlue : BridgeTheme.textSecondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(path)
                                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .multilineTextAlignment(.leading)
                                        if let hint = lineHint {
                                            Text(hint)
                                                .font(.system(size: 11))
                                                .foregroundStyle(BridgeTheme.textSecondary)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 19, weight: .semibold))
                                        .foregroundStyle(isSelected ? BridgeTheme.primaryBlue : BridgeTheme.borderStrong)
                                }
                                .padding(11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(isSelected ? BridgeTheme.primaryBlueSoft : Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .stroke(isSelected ? BridgeTheme.primaryBlue : BridgeTheme.borderStrong, lineWidth: isSelected ? 1.6 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Before / After Comparison (stacks gracefully on narrow widths for long paths!)
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Phạm vi hiện tại (\(se.current_paths.count) tệp)")
                                .font(.system(size: 11.8, weight: .bold))
                                .foregroundStyle(BridgeTheme.textSecondary)
                            ForEach(se.current_paths, id: \.self) { path in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "doc.text")
                                        .font(.system(size: 11))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                        .padding(.top, 2)
                                    Text(path)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(BridgeTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                            }
                        }

                        Divider().overlay(BridgeTheme.borderSubtle)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Phạm vi sau khi duyệt (\(afterCount) tệp)")
                                .font(.system(size: 11.8, weight: .bold))
                                .foregroundStyle(greenPillFg)
                            ForEach(dynamicAfterPaths, id: \.self) { path in
                                let isAdded = selectedPaths.contains { $0.caseInsensitiveCompare(path) == .orderedSame }
                                    && !se.current_paths.contains { $0.caseInsensitiveCompare(path) == .orderedSame }
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: isAdded ? "plus" : "doc.text")
                                        .font(.system(size: 11, weight: isAdded ? .bold : .regular))
                                        .foregroundStyle(isAdded ? greenPillFg : BridgeTheme.textSecondary)
                                        .padding(.top, 2)
                                    Text(path)
                                        .font(.system(size: 11.5, weight: isAdded ? .bold : .regular, design: .monospaced))
                                        .foregroundStyle(isAdded ? greenPillFg : BridgeTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(isAdded ? greenPillBg : Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(isAdded ? greenPillBorder : BridgeTheme.borderSubtle, lineWidth: 1)
                                )
                            }
                        }
                    }
                    .padding(11)
                    .background(BridgeTheme.bgShell)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BridgeTheme.borderSubtle, lineWidth: 1))

                    // Live Scope-Drift Banner (shown when task scope changed while bottom sheet was open!)
                    if driftDetected {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(BridgeTheme.amber)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Phạm vi task vừa thay đổi trong lúc hộp duyệt đang mở")
                                    .font(.system(size: 12.2, weight: .bold))
                                    .foregroundStyle(Color(red: 0.45, green: 0.24, blue: 0.04))
                                Text("Phần chênh lệch ở trên đã được cập nhật theo phạm vi mới nhất. Vui lòng kiểm tra lại và bấm xác nhận.")
                                    .font(.system(size: 11.8))
                                    .foregroundStyle(Color(red: 0.49, green: 0.29, blue: 0.06))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BridgeTheme.amberSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BridgeTheme.amberBorder, lineWidth: 1.2))
                    }

                    // Info banner explaining 2-step separation
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(BridgeTheme.primaryBlue)
                            .padding(.top, 1)
                        Text("Việc duyệt chỉ lưu danh sách tệp mục tiêu mới của task. Sau khi lưu, bạn chủ động bấm 'Chạy bước sửa' trên flowcard.")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(red: 0.12, green: 0.23, blue: 0.54))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BridgeTheme.primaryBlueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))

                    if !inlineError.isEmpty {
                        Text(inlineError)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(roseFg)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(roseBg)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(roseBorder, lineWidth: 1))
                    }

                    // Collapsible details & evidence + Workspace Picker link
                    BridgeCard {
                        DisclosureGroup(isExpanded: $detailsExpanded) {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("Nguồn bằng chứng: \(se.proposer_label)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                Text("Lý do: \(se.reason)")
                                    .font(.system(size: 12.2))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if !se.evidence_refs.isEmpty {
                                    Text("Vị trí bằng chứng (chỉ dùng xem bằng chứng, không gắn số dòng vào phạm vi): \(se.evidence_refs.map { $0.display_label }.joined(separator: ", "))")
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(BridgeTheme.primaryBlue)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if let openPicker = onSwitchToWorkspacePicker {
                                    Button {
                                        openPicker()
                                    } label: {
                                        Label("Chọn thêm tệp khác trong workspace", systemImage: "folder.badge.plus")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(BridgeTheme.primaryBlue)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(BridgeTheme.primaryBlueSoft)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            Text("Chi tiết yêu cầu & nguồn bằng chứng")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                        }
                    }

                    // Stacked Action Buttons (`Duyệt thêm N tệp` | `Từ chối yêu cầu` | `Quay lại`)
                    VStack(spacing: 9) {
                        BusyActionButton(
                            title: driftDetected
                                ? "✓ Xác nhận duyệt thêm \(selCount) tệp"
                                : "Duyệt thêm \(selCount) tệp",
                            busyTitle: "Đang lưu phạm vi...",
                            style: .primaryBlue,
                            isBusy: isBusy,
                            isEnabled: se.can_approve_da3 && selCount > 0 && !isBusy,
                            fullWidth: true
                        ) {
                            inlineError = ""
                            let baseToSend = frozenBasePaths.isEmpty ? se.current_paths : frozenBasePaths
                            store.decideScopeExpansion(
                                taskId: item.taskId,
                                approvalId: se.approval_id,
                                approve: true,
                                expectedBasePaths: baseToSend,
                                selectedAddPaths: selectedPaths,
                                reconfirmedAfterDrift: driftDetected,
                                onError: { err in
                                    inlineError = err
                                    if err.hasPrefix("STALE_SCOPE") {
                                        driftDetected = true
                                        frozenBasePaths = liveScope.current_paths
                                    }
                                },
                                onSuccess: {
                                    dismiss()
                                }
                            )
                        }

                        Button {
                            guard !isBusy, se.can_approve_da3 else { return }
                            Haptics.tapLight()
                            inlineError = ""
                            store.decideScopeExpansion(
                                taskId: item.taskId,
                                approvalId: se.approval_id,
                                approve: false,
                                expectedBasePaths: frozenBasePaths.isEmpty ? se.current_paths : frozenBasePaths,
                                onError: { err in
                                    inlineError = err
                                },
                                onSuccess: {
                                    dismiss()
                                }
                            )
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 12.5, weight: .bold))
                                Text("Từ chối yêu cầu")
                                    .font(.system(size: 13.5, weight: .bold))
                            }
                            .foregroundStyle(roseFg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(roseBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(roseBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(isBusy || !se.can_approve_da3)

                        Button {
                            Haptics.tapLight()
                            dismiss()
                        } label: {
                            Text("Quay lại")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BridgeTheme.borderStrong, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(isBusy)
                    }
                }
                .padding(16)
            }
            .background(Color.white)
            .onAppear {
                if !initialized {
                    initialized = true
                    frozenBasePaths = item.scope.current_paths
                    let cands = candidateList
                    if item.scope.selection_mode == "choose_candidates" && cands.count > 1 {
                        selectedPaths = []
                    } else {
                        selectedPaths = cands
                    }
                }
            }
            .onChange(of: liveScope.current_paths) { latestPaths in
                guard initialized else { return }
                let oldSet = Set(frozenBasePaths.map { $0.lowercased() })
                let newSet = Set(latestPaths.map { $0.lowercased() })
                if oldSet != newSet {
                    driftDetected = true
                    frozenBasePaths = latestPaths
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                    .disabled(isBusy)
                }
            }
        }
    }
}

// MARK: - Workspace File Picker Bottom Sheet (DA3 file selection — replaces raw manual path typing!)

struct ManualScopeRequestSheetView: View {
    @ObservedObject var store: MobileSyncStore
    let step: MobileOriginalStepDto
    let onCreated: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var searchQuery: String = ""
    @State private var workspaceFiles: [String] = []
    @State private var totalWorkspaceFiles: Int = 0
    @State private var selectedPaths: [String] = []
    @State private var reasonInput: String = ""
    @State private var loadingFiles: Bool = false
    @State private var inlineError: String = ""

    private var isBusy: Bool {
        store.isActionBusy("scope_req_\(step.task_id)")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Chọn tệp trong workspace cho \(step.task_id)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(BridgeTheme.textMuted)
                        TextField("Lọc theo tên tệp, ví dụ: renderProjectVideo.test.ts...", text: $searchQuery)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .font(.system(size: 13))
                            .onSubmit {
                                loadWorkspaceFiles()
                            }
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                                loadWorkspaceFiles()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(BridgeTheme.textMuted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                    .background(BridgeTheme.bgShell)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BridgeTheme.borderStrong, lineWidth: 1))
                    .onChange(of: searchQuery) { _ in
                        loadWorkspaceFiles()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                if loadingFiles && workspaceFiles.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Đang tải danh sách tệp trong workspace...")
                            .font(.system(size: 13))
                            .foregroundStyle(BridgeTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if workspaceFiles.isEmpty {
                    Text("Không tìm thấy tệp phù hợp ngoài phạm vi hiện tại.")
                        .font(.system(size: 13))
                        .foregroundStyle(BridgeTheme.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 7) {
                            Text("Hiển thị \(workspaceFiles.count)/\(totalWorkspaceFiles) tệp khả dụng · Chạm để chọn")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(BridgeTheme.textMuted)
                                .padding(.bottom, 2)

                            ForEach(workspaceFiles, id: \.self) { filePath in
                                let isSel = selectedPaths.contains(where: { $0.caseInsensitiveCompare(filePath) == .orderedSame })
                                Button {
                                    Haptics.tapLight()
                                    if isSel {
                                        selectedPaths.removeAll(where: { $0.caseInsensitiveCompare(filePath) == .orderedSame })
                                    } else {
                                        selectedPaths.append(filePath)
                                    }
                                } label: {
                                    HStack(alignment: .center, spacing: 9) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 13))
                                            .foregroundStyle(isSel ? BridgeTheme.primaryBlue : BridgeTheme.textSecondary)
                                        Text(filePath)
                                            .font(.system(size: 12.2, weight: isSel ? .bold : .medium, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 4)
                                        Image(systemName: isSel ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 18))
                                            .foregroundStyle(isSel ? BridgeTheme.primaryBlue : BridgeTheme.borderStrong)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(isSel ? BridgeTheme.primaryBlueSoft : BridgeTheme.bgShell)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(isSel ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: isSel ? 1.5 : 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    TextField("Lý do bổ sung (tùy chọn)...", text: $reasonInput)
                        .font(.system(size: 13))
                        .padding(10)
                        .background(BridgeTheme.bgShell)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(BridgeTheme.borderSubtle, lineWidth: 1))

                    if !inlineError.isEmpty {
                        Text(inlineError)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(BridgeTheme.dangerRed)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    BusyActionButton(
                        title: "Xem và duyệt \(selectedPaths.count) tệp đã chọn",
                        busyTitle: "Đang kiểm tra tệp...",
                        style: .primaryBlue,
                        isBusy: isBusy,
                        isEnabled: !selectedPaths.isEmpty && !isBusy,
                        fullWidth: true
                    ) {
                        let reasonClean = reasonInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalReason = reasonClean.isEmpty
                            ? "Bổ sung tệp từ bộ chọn workspace theo thẩm quyền DA3."
                            : reasonClean
                        inlineError = ""
                        store.requestScopeExpansion(
                            taskId: step.task_id,
                            addPaths: selectedPaths,
                            reason: finalReason,
                            source: "workspace_picker",
                            proposerLabel: "Người dùng (DA3) · chọn từ workspace",
                            onError: { err in
                                inlineError = err
                            },
                            onSuccess: { _ in
                                onCreated()
                            }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
            .background(Color.white)
            .navigationTitle("Chọn tệp trong workspace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Quay lại") { dismiss() }
                        .disabled(isBusy)
                }
            }
            .onAppear {
                loadWorkspaceFiles()
            }
        }
    }

    private func loadWorkspaceFiles() {
        loadingFiles = true
        inlineError = ""
        store.listWorkspaceFiles(
            taskId: step.task_id,
            query: searchQuery,
            limit: 80,
            onError: { err in
                loadingFiles = false
                inlineError = err
            },
            onResult: { files, total in
                loadingFiles = false
                workspaceFiles = files
                totalWorkspaceFiles = total
            }
        )
    }
}
