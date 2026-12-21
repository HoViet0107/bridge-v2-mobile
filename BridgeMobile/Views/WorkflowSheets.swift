import SwiftUI

// MARK: - Preserved Workflow Inspection & 2-Step DA3 Scope Expansion Sheets (09, 10A, 10B)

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
        if let fullPromptOverride, !fullPromptOverride.isEmpty {
            return fullPromptOverride
        }
        if let fullEntry = store.expandedFullTurnReports[liveTurn.turn_id], !fullEntry.prompt.isEmpty {
            return fullEntry.prompt
        }
        return liveTurn.prompt_text
    }

    var body: some View {
        let turn = liveTurn
        let fullEntry = store.expandedFullTurnReports[turn.turn_id]
        let rawReportText = (fullEntry?.report.isEmpty == false) ? fullEntry!.report : turn.report_text
        let viReportText = (fullEntry?.translatedVi.isEmpty == false) ? fullEntry!.translatedVi : turn.translated_report_vi
        let isLoadingFullReport = store.loadingFullTurnIds.contains(turn.turn_id)
        let isReportTruncated = (turn.report_truncated || turn.report_text.contains("[… Đã rút gọn")) && fullEntry == nil
        let isAnalyzingTurn = (turn.turn_analysis?.status == "loading") || store.isActionBusy("an_turn_\(turn.turn_id)")
        let translateKey = turn.evidence_key
        let translating = turn.is_translating || (!translateKey.isEmpty && store.isActionBusy("tr_turn_\(turn.turn_id)"))

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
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

                        BusyActionButton(
                            title: "Phân tích lượt này",
                            busyTitle: "Đang phân tích (Helium/Hydrogen)...",
                            icon: "wand.and.stars",
                            style: .outline,
                            isBusy: isAnalyzingTurn,
                            isEnabled: store.isConnectedToPc,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "an_turn_\(turn.turn_id)",
                                action: "streamlined_analyze_turn",
                                payload: [
                                    "task_id": .string(turn.task_id),
                                    "turn_id": .string(turn.turn_id)
                                ]
                            )
                        }

                        if let ta = turn.turn_analysis {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    if ta.status == "loading" {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: ta.status == "error" ? "exclamationmark.triangle.fill" : "wand.and.stars")
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(ta.status == "error" ? BridgeTheme.dangerRed : BridgeTheme.primaryBlue)
                                    }
                                    Text("Phân tích lượt · \(ta.agent_label.isEmpty ? "Helium/Hydrogen" : ta.agent_label)")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(ta.status == "error" ? BridgeTheme.dangerRed : BridgeTheme.primaryBlue)
                                    Spacer()
                                    if !ta.updated_at_label.isEmpty {
                                        Text(ta.updated_at_label)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(BridgeTheme.textMuted)
                                    }
                                }
                                if ta.status == "loading" {
                                    Text("Đang đọc toàn bộ dữ liệu lượt chạy và tóm tắt bằng tác nhân nhẹ...")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                } else if !ta.analysis_vi.isEmpty {
                                    Text(ta.analysis_vi)
                                        .font(.system(size: 12.2))
                                        .foregroundStyle(BridgeTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 9).fill(ta.status == "error" ? BridgeTheme.dangerSoft : BridgeTheme.primaryBlueSoft))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(ta.status == "error" ? BridgeTheme.dangerBorder : BridgeTheme.primaryBlueBorder, lineWidth: 1))
                        }
                    }

                    BridgeCard {
                        HStack {
                            Text(turn.has_report ? "Báo cáo của lượt này" : "Tình trạng dữ liệu báo cáo")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(BridgeTheme.textPrimary)

                            Spacer()

                            if turn.has_report && !rawReportText.isEmpty {
                                if !translateKey.isEmpty {
                                    Button {
                                        if !viReportText.isEmpty {
                                            showViReport.toggle()
                                        } else {
                                            showViReport = true
                                            store.dispatchCommand(
                                                busyKey: "tr_turn_\(turn.turn_id)",
                                                action: "translate_text",
                                                payload: [
                                                    "source_key": .string(translateKey),
                                                    "text": .string(rawReportText)
                                                ]
                                            )
                                        }
                                    } label: {
                                        Label(
                                            translating
                                                ? "Đang dịch..."
                                                : (!viReportText.isEmpty && showViReport ? "Bản gốc" : "Dịch TV"),
                                            systemImage: "globe"
                                        )
                                        .font(.system(size: 11.5, weight: .semibold))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(translating)
                                }

                                Button {
                                    let txt = (!viReportText.isEmpty && showViReport)
                                        ? viReportText
                                        : rawReportText
                                    store.copyToClipboard(txt)
                                } label: {
                                    Label("Chép", systemImage: "doc.on.doc")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        if !turn.translation_error.isEmpty && viReportText.isEmpty && !translating {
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
                            let repDisplay = (!viReportText.isEmpty && showViReport)
                                ? viReportText
                                : rawReportText
                            Style3BFormattedDocumentView(
                                store: store,
                                documentId: "turn_rep_\(turn.turn_id)_\(showViReport ? "vi" : "raw")_\(fullEntry != nil ? "full" : "prev")",
                                rawText: repDisplay,
                                isError: turn.outcome_tone == "red"
                            )

                            if isReportTruncated {
                                BusyActionButton(
                                    title: "Xem đầy đủ báo cáo lượt này",
                                    busyTitle: "Đang tải toàn bộ báo cáo...",
                                    icon: "doc.text.magnifyingglass",
                                    style: .outline,
                                    isBusy: isLoadingFullReport,
                                    isEnabled: store.isConnectedToPc,
                                    fullWidth: true
                                ) {
                                    store.fetchFullTurnReport(taskId: turn.task_id, turnId: turn.turn_id)
                                }
                            }
                        }
                    }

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
                                        title: "Chép Prompt kỹ thuật",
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
                                title: "Chạy lại bước này",
                                icon: "arrow.clockwise",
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
            if !step.objective_summary.isEmpty {
                Text(step.objective_summary)
                    .font(.system(size: 12))
                    .foregroundStyle(BridgeTheme.textSecondary)
                    .lineLimit(2)
            }
            HStack(spacing: 6) {
                StatusPill(text: step.state_label, tone: step.state_tone)
                if !step.model_tier.isEmpty {
                    StatusPill(text: step.model_tier, tone: "gray", showDot: false)
                }
                Spacer()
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
                                isError: step.state_tone == "red"
                            )
                        }
                    }

                    if !effectivePromptText.isEmpty {
                        BridgeCard {
                            DisclosureGroup(isExpanded: $showPrompt) {
                                VStack(alignment: .leading, spacing: 8) {
                                    BusyActionButton(
                                        title: "Chép toàn bộ Prompt",
                                        busyTitle: "Đang tải Prompt...",
                                        style: .outline,
                                        isBusy: loadingFullPrompt,
                                        fullWidth: true
                                    ) {
                                        if step.prompt_truncated && fullPromptOverride == nil {
                                            loadingFullPrompt = true
                                            store.dispatchCommand(
                                                busyKey: "full_prompt_\(step.operation_id)",
                                                action: "read_artifact_detail",
                                                payload: ["artifact_id": .string("prompt:\(step.operation_id)")]
                                            ) { resp in
                                                loadingFullPrompt = false
                                                let txt = resp.resolvedArtifactContentMd ?? effectivePromptText
                                                fullPromptOverride = txt
                                                store.copyToClipboard(txt)
                                            }
                                        } else {
                                            store.copyToClipboard(effectivePromptText)
                                        }
                                    }

                                    Text(effectivePromptText)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                        .textSelection(.enabled)
                                }
                                .padding(.top, 6)
                            } label: {
                                Text("Prompt đã gửi cho Agent")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgShell)
            .navigationTitle("Bước #\(step.sequence_order): \(step.kind_label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(BridgeTheme.textMuted)
                    }
                }
            }
        }
    }
}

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
    @State private var showAllScopePaths: Bool = false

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

                    VStack(alignment: .leading, spacing: 10) {
                        let displayedCurrentPaths: [String] = (showAllScopePaths || se.current_paths.count <= 5)
                            ? se.current_paths
                            : Array(se.current_paths.suffix(4))
                        let displayedAfterPaths: [String] = {
                            if showAllScopePaths || dynamicAfterPaths.count <= 5 {
                                return dynamicAfterPaths
                            }
                            let addedOnly = dynamicAfterPaths.filter { path in
                                selectedPaths.contains { $0.caseInsensitiveCompare(path) == .orderedSame }
                                    && !se.current_paths.contains { $0.caseInsensitiveCompare(path) == .orderedSame }
                            }
                            let existingTail = dynamicAfterPaths.filter { path in
                                !addedOnly.contains { $0.caseInsensitiveCompare(path) == .orderedSame }
                            }.suffix(3)
                            return addedOnly + Array(existingTail)
                        }()

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Phạm vi hiện tại (\(se.current_paths.count) tệp)")
                                .font(.system(size: 11.8, weight: .bold))
                                .foregroundStyle(BridgeTheme.textSecondary)
                            ForEach(displayedCurrentPaths, id: \.self) { path in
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
                            ForEach(displayedAfterPaths, id: \.self) { path in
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

                        if se.current_paths.count > 5 || dynamicAfterPaths.count > 5 {
                            Button {
                                BridgeTheme.tapLight()
                                showAllScopePaths.toggle()
                            } label: {
                                Text(showAllScopePaths
                                     ? "Thu gọn danh sách tệp"
                                     : "Xem tất cả \(max(se.current_paths.count, dynamicAfterPaths.count)) tệp trong phạm vi")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.primaryBlue)
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(11)
                    .background(BridgeTheme.bgShell)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BridgeTheme.borderSubtle, lineWidth: 1))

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
                                    Text("Vị trí bằng chứng: \(se.evidence_refs.map { $0.display_label }.joined(separator: ", "))")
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
                }
            }
            .navigationTitle("Duyệt mở rộng phạm vi (10A)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                        .disabled(isBusy)
                }
            }
        }
    }
}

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
