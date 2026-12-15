import SwiftUI

struct WorkflowsView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var inspectedStep: MobileWorkflowStepDto?
    @State private var pendingConfirmedAction: MobileBannerActionDto?

    private var wf: MobileWorkflowsDto {
        store.state.workflows
    }

    private let executionModes: [(id: String, label: String)] = [
        ("read_only", "Chỉ Đọc & Lập kế hoạch"),
        ("manual", "Chạy Từng Bước"),
        ("selected_task", "Tự động: Tác vụ đang chọn"),
        ("bounded_auto", "Tự động: Hàng đợi")
    ]

    var body: some View {
        let primaryBusy = wf.action_busy || store.isActionBusy("wf_run_primary")
        let isCancelling = wf.is_cancelling || store.isActionBusy("wf_cancel")

        VStack(spacing: 0) {
            TopSyncHeaderBar(store: store)
            Divider().overlay(BridgeTheme.borderSubtle)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Top Task & Control Card (`Bảng 2 - Trái`)
                    BridgeCard {
                        // Task Dropdown Selector
                        Menu {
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
                        } label: {
                            HStack {
                                Text(wf.active_task_id.isEmpty
                                     ? "Chưa có tác vụ quy trình"
                                     : "\(wf.active_task_id): \(wf.active_task_title)")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textMuted)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(BridgeTheme.bgSubtle)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                            )
                        }
                        .disabled(primaryBusy || store.isActionBusy("select_task"))

                        // Status & Progress Pill
                        HStack(spacing: 8) {
                            StatusPill(
                                text: wf.total_steps > 0
                                    ? "\(wf.active_task_state_label) · \(wf.completed_steps)/\(wf.total_steps) bước"
                                    : wf.control_label,
                                tone: wf.active_task_state_tone
                            )
                            Spacer()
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
                        }

                        // Execution Mode + Primary Run Button + Red `⏹ Hủy` Button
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
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(BridgeTheme.textPrimary)
                                        .lineLimit(1)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(BridgeTheme.textMuted)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(BridgeTheme.bgSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(BridgeTheme.borderStrong, lineWidth: 1)
                                )
                            }
                            .disabled(primaryBusy || store.isActionBusy("wf_mode"))

                            Spacer(minLength: 2)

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

                    // Server-Driven Dynamic Root-Cause / Permission / Stop Banner (or legacy fallback)
                    if let dynamicBanner = wf.banner {
                        serverDrivenBannerCard(dynamicBanner, primaryBusy: primaryBusy)
                    } else if !wf.banner_text.isEmpty {
                        contextualBannerCard(primaryBusy: primaryBusy)
                    }

                    // Vertical Connected DAG Step Cards
                    if wf.active_task_steps.isEmpty {
                        BridgeCard {
                            Text("Chưa có sơ đồ DAG nào đang mở")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)
                            Text("Sang tab Tương tác, bật 'Lập kế hoạch: BẬT' và nhắn yêu cầu cho Codex để tạo quy trình tự động.")
                                .font(.system(size: 13))
                                .foregroundStyle(BridgeTheme.textSecondary)
                        }
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(wf.active_task_steps.enumerated()), id: \.element.id) { idx, step in
                                Button {
                                    Haptics.tapLight()
                                    inspectedStep = step
                                } label: {
                                    WorkflowStepCardView(step: step)
                                }
                                .buttonStyle(.plain)

                                if idx + 1 < wf.active_task_steps.count {
                                    VStack(spacing: 0) {
                                        Rectangle()
                                            .fill(BridgeTheme.borderStrong)
                                            .frame(width: 2, height: 14)
                                        Image(systemName: "arrowtriangle.down.fill")
                                            .font(.system(size: 8))
                                            .foregroundStyle(BridgeTheme.borderStrong)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 2)
                                }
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
        }
        .sheet(item: $inspectedStep) { step in
            StepInspectorSheetView(store: store, operationId: step.operation_id, initialStep: step)
                .presentationDetents([.fraction(0.76), .large])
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

            // Context-specific action buttons (all protected by `< 16ms` busy-lock!)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if wf.can_fast_accept_verified {
                        BusyActionButton(
                            title: "✓ Chốt Đạt & Bỏ qua Sửa đổi",
                            busyTitle: "Đang chốt...",
                            style: .emerald,
                            isBusy: store.isActionBusy("wf_fast_accept"),
                            isEnabled: !primaryBusy
                        ) {
                            store.dispatchCommand(
                                busyKey: "wf_fast_accept",
                                action: "fast_accept_verified",
                                payload: ["task_id": .string(wf.active_task_id)]
                            )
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

/// iOS Bottom Sheet Inspector (`Bảng 2 - Phải` — Observes live `store` state + Style 3B Evidence + On-Demand Full Prompt)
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
                    // Concise Mission Box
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

                    // Adaptive Routing Read-Only Card (`CX1..CX4`)
                    BridgeCard {
                        Text("Điều phối thích ứng (Tự động khóa chọn tay)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(BridgeTheme.textMuted)
                        Text("\(step.complexity) · Model: \(step.model_tier.isEmpty ? "native" : step.model_tier) · Suy luận: \(step.effort.isEmpty ? "auto" : step.effort)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(BridgeTheme.primaryBlue)
                        if !step.routing_rationale.isEmpty {
                            Text(step.routing_rationale)
                                .font(.system(size: 12))
                                .foregroundStyle(BridgeTheme.textSecondary)
                        }
                        if !step.target_paths.isEmpty {
                            Text("Tệp mục tiêu: \(step.target_paths.joined(separator: ", "))")
                                .font(.system(size: 12))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                    }

                    // 7 Handover Gates (`HG-01..HG-07`)
                    let gateOk = step.gate_blocker.isEmpty
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Circle()
                                .fill(gateOk ? BridgeTheme.emerald : BridgeTheme.amber)
                                .frame(width: 8, height: 8)
                            Text("Đạt \(step.gates_passed) / \(max(7, step.gates_total)) Cổng Kiểm tra (HG-01..07)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(gateOk ? BridgeTheme.emerald : BridgeTheme.amber)
                        }
                        if !step.gate_blocker.isEmpty {
                            Text(step.gate_blocker)
                                .font(.system(size: 12))
                                .foregroundStyle(BridgeTheme.dangerRed)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(gateOk ? BridgeTheme.emeraldSoft : BridgeTheme.amberSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(gateOk ? BridgeTheme.emeraldBorder : BridgeTheme.amberBorder, lineWidth: 1)
                    )

                    // Evidence Card (`3.600 B` default tunable limit + Style 3B + Live Translate + Copy)
                    BridgeCard {
                        HStack {
                            Text("Bằng chứng / Kết quả (\(store.state.settings.evidence_handover_max_bytes) B)")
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

                        if !step.translation_error.isEmpty && step.translated_evidence_vi.isEmpty && !translating {
                            Text("⚠️ Lỗi dịch TV: \(step.translation_error)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(BridgeTheme.dangerRed)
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

                    // Prompt Copy & Collapsible Technical Prompt (`PAM01` / `PAM02` — fetches 100% full prompt on demand if truncated)
                    BridgeCard {
                        BusyActionButton(
                            title: "📋 Chép Prompt (\(step.assembly_mode.isEmpty ? "PAM01" : step.assembly_mode))",
                            busyTitle: "Đang tải đủ Prompt...",
                            style: .outline,
                            isBusy: loadingFullPrompt,
                            isEnabled: !effectivePromptText.isEmpty,
                            fullWidth: true
                        ) {
                            if step.prompt_truncated && fullPromptOverride == nil {
                                fetchFullPromptIfNeeded(andCopy: true)
                            } else {
                                store.copyToClipboard(effectivePromptText)
                            }
                        }

                        if !effectivePromptText.isEmpty {
                            DisclosureGroup(isExpanded: $showPrompt) {
                                VStack(alignment: .leading, spacing: 6) {
                                    if loadingFullPrompt {
                                        ProgressView("Đang tải đầy đủ Prompt từ máy tính PC...")
                                            .font(.system(size: 11.5))
                                    }
                                    Text(effectivePromptText)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                        .padding(.top, 6)
                                        .textSelection(.enabled)
                                }
                            } label: {
                                Text(step.prompt_truncated && fullPromptOverride == nil
                                     ? "Xem Prompt kỹ thuật đã gửi (Tải đầy đủ)"
                                     : "Xem Prompt kỹ thuật đã gửi")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                            }
                            .onChange(of: showPrompt) { expanded in
                                if expanded && step.prompt_truncated && fullPromptOverride == nil {
                                    fetchFullPromptIfNeeded(andCopy: false)
                                }
                            }
                        }

                        if step.can_retry && !store.state.workflows.action_busy {
                            BusyActionButton(
                                title: "↻ Chạy lại bước này",
                                style: .primaryBlue,
                                isBusy: store.isActionBusy("retry_\(step.operation_id)"),
                                fullWidth: true
                            ) {
                                store.dispatchCommand(
                                    busyKey: "retry_\(step.operation_id)",
                                    action: "retry_step",
                                    payload: ["operation_id": .string(step.operation_id)]
                                )
                                dismiss()
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgShell)
            .navigationTitle("Bước \(step.sequence_order): \(step.kind_label) · \(step.slot_name)")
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
