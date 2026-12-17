import SwiftUI

// MARK: - Nhóm 4: Shared Selector Sheets (24 Project, 25/26 Workflow Switcher, 28 Filter & Sort)

struct ProjectSelectorSheetView: View {
    @ObservedObject var store: MobileSyncStore
    @Environment(\.dismiss) private var dismiss

    @State private var searchQuery: String = ""
    @State private var showRegisterForm: Bool = false
    @State private var newName: String = ""
    @State private var newWorkspacePath: String = ""

    private var isWorkflowOrSlotBusy: Bool {
        store.state.workflows.action_busy || store.state.slots.contains(where: { $0.is_busy || $0.is_connecting })
    }

    private var filteredProjects: [MobileProjectDto] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return store.state.projects }
        return store.state.projects.filter {
            $0.name.lowercased().contains(q) || $0.workspace_path.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BridgeSearchField(placeholder: "Tìm tên dự án hoặc đường dẫn...", text: $searchQuery)

                    if isWorkflowOrSlotBusy {
                        BridgeCard(background: BridgeTheme.amberSoft, border: BridgeTheme.amberBorder) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "lock.fill")
                                    .foregroundColor(BridgeTheme.amber)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Tạm khóa chuyển dự án")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                    Text("Đang có bước quy trình hoặc Agent thực thi. Hãy đợi hoàn tất hoặc tạm dừng trước khi đổi dự án.")
                                        .font(.system(size: 12))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                }
                            }
                        }
                    }

                    if store.state.projects.isEmpty {
                        BridgeEmptyStateCard(
                            icon: "folder.badge.questionmark",
                            title: "Chưa có dự án nào được đăng ký",
                            message: "Thêm dự án mới bên dưới hoặc chọn dự án trên Bridge V2 PC."
                        )
                    } else if filteredProjects.isEmpty {
                        BridgeEmptyStateCard(
                            icon: "magnifyingglass",
                            title: "Không tìm thấy dự án khớp",
                            message: "Thử tìm với tên thư mục khác.",
                            actionLabel: "Xóa bộ lọc"
                        ) {
                            searchQuery = ""
                        }
                    } else {
                        VStack(spacing: 8) {
                            ForEach(filteredProjects) { proj in
                                let switching = store.isActionBusy("sel_proj_\(proj.project_id)")
                                Button {
                                    guard !proj.is_selected && !isWorkflowOrSlotBusy && !switching else { return }
                                    BridgeTheme.tapLight()
                                    store.dispatchCommand(
                                        busyKey: "sel_proj_\(proj.project_id)",
                                        action: "select_project",
                                        payload: ["project_id": .string(proj.project_id)],
                                        successToast: "Đã chuyển sang dự án \(proj.name)."
                                    ) { _ in
                                        dismiss()
                                    }
                                } label: {
                                    BridgeCard(
                                        background: proj.is_selected ? BridgeTheme.primaryBlueSoft : BridgeTheme.bgSurface,
                                        border: proj.is_selected ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle
                                    ) {
                                        HStack(alignment: .center, spacing: 10) {
                                            Image(systemName: proj.is_selected ? "checkmark.circle.fill" : "folder.fill")
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundColor(proj.is_selected ? BridgeTheme.primaryBlue : BridgeTheme.textSecondary)

                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(spacing: 6) {
                                                    Text(proj.name)
                                                        .font(.system(size: 14.5, weight: .bold))
                                                        .foregroundColor(BridgeTheme.textPrimary)
                                                    if proj.is_selected {
                                                        StatusPill(text: "Đang chọn", tone: "blue", showDot: false)
                                                    }
                                                }
                                                Text(proj.workspace_path)
                                                    .font(.system(size: 11.5, design: .monospaced))
                                                    .foregroundColor(BridgeTheme.textSecondary)
                                                    .lineLimit(2)
                                            }
                                            Spacer()
                                            if switching {
                                                ProgressView().scaleEffect(0.8)
                                            }
                                        }
                                    }
                                }
                                .disabled(proj.is_selected || isWorkflowOrSlotBusy || switching)
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Register New Project Section
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        Button {
                            withAnimation { showRegisterForm.toggle() }
                        } label: {
                            HStack {
                                Label("Đăng ký dự án mới trên PC", systemImage: "folder.badge.plus")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundColor(BridgeTheme.primaryBlue)
                                Spacer()
                                Image(systemName: showRegisterForm ? "chevron.up" : "chevron.down")
                                    .foregroundColor(BridgeTheme.textMuted)
                            }
                        }
                        .buttonStyle(.plain)

                        if showRegisterForm {
                            VStack(spacing: 8) {
                                TextField("Tên hiển thị (VD: VidiSub)", text: $newName)
                                    .font(.system(size: 13.5))
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.bgSubtle))

                                TextField("Đường dẫn thư mục trên Windows (C:\\...)", text: $newWorkspacePath)
                                    .font(.system(size: 12.5, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .disableAutocorrection(true)
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(BridgeTheme.bgSubtle))

                                BusyActionButton(
                                    title: "Thêm & Chọn dự án",
                                    icon: "plus.circle.fill",
                                    style: .primaryBlue,
                                    isBusy: store.isActionBusy("reg_proj"),
                                    isEnabled: !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        && !newWorkspacePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        && !isWorkflowOrSlotBusy,
                                    fullWidth: true
                                ) {
                                    let n = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                                    let p = newWorkspacePath.trimmingCharacters(in: .whitespacesAndNewlines)
                                    store.dispatchCommand(
                                        busyKey: "reg_proj",
                                        action: "register_project",
                                        payload: [
                                            "name": .string(n),
                                            "workspace_path": .string(p)
                                        ]
                                    ) { _ in
                                        newName = ""
                                        newWorkspacePath = ""
                                        showRegisterForm = false
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Chuyển dự án (24)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

struct WorkflowQuickSelectorSheetView: View {
    @ObservedObject var store: MobileSyncStore
    @Binding var savedQuery: String
    @Binding var savedFilter: WorkflowsView.WorkflowFilterChip
    @Environment(\.dismiss) private var dismiss

    private var matchingTasks: [MobileTaskSummaryDto] {
        let q = savedQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.state.workflows.tasks.filter { task in
            if q.isEmpty { return true }
            return task.task_id.lowercased().contains(q)
                || task.title.lowercased().contains(q)
                || task.objective.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                BridgeSearchField(placeholder: "Tìm quy trình nhanh...", text: $savedQuery)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)

                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(matchingTasks) { task in
                            let isCurrent = (task.task_id == store.state.workflows.active_task_id)
                            let wp = BridgeTheme.workStatusPalette(state: task.state, userAccepted: task.user_accepted)
                            Button {
                                BridgeTheme.tapLight()
                                store.dispatchCommand(
                                    busyKey: "quick_sel_\(task.task_id)",
                                    action: "select_task",
                                    payload: ["task_id": .string(task.task_id)]
                                )
                                store.navigateToWorkflowStep(task.task_id)
                                dismiss()
                            } label: {
                                BridgeCard(
                                    background: isCurrent ? BridgeTheme.primaryBlueSoft : BridgeTheme.bgSurface,
                                    border: isCurrent ? BridgeTheme.primaryBlueBorder : BridgeTheme.borderSubtle
                                ) {
                                    HStack {
                                        Text(task.task_id)
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .foregroundColor(BridgeTheme.primaryBlue)
                                        Spacer()
                                        Text(task.state_label.isEmpty ? "Đang theo dõi" : task.state_label)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(wp.fg)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(Capsule().fill(wp.bg))
                                    }
                                    Text(task.title.isEmpty ? task.objective : task.title)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                }
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Chọn quy trình (25/26)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

struct UnifiedFilterSortSheetView: View {
    enum SortMode: String, CaseIterable {
        case newestFirst = "Mới nhất trước"
        case attentionFirst = "Cần xử lý lên đầu"
        case titleAscending = "Theo tên A → Z"
    }

    let title: String
    @Binding var sortMode: SortMode
    @Binding var onlyActionRequired: Bool
    let onReset: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Sắp xếp") {
                    ForEach(SortMode.allCases, id: \.self) { mode in
                        Button {
                            BridgeTheme.tapLight()
                            sortMode = mode
                        } label: {
                            HStack {
                                Text(mode.rawValue)
                                    .foregroundColor(BridgeTheme.textPrimary)
                                Spacer()
                                if sortMode == mode {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(BridgeTheme.primaryBlue)
                                }
                            }
                        }
                    }
                }

                Section("Lọc nhanh") {
                    Toggle("Chỉ hiển thị mục cần bạn xử lý", isOn: $onlyActionRequired)
                }

                Section {
                    Button("Đặt lại mặc định", role: .destructive) {
                        onReset()
                        dismiss()
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
