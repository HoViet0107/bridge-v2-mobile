import SwiftUI

// MARK: - Root Header & Shared UI Atoms (Light Theme, iOS 16.6+)

struct AppRootHeaderBar: View {
    @ObservedObject var store: MobileSyncStore
    @ObservedObject private var notifCenter: NotificationCenterStore
    var unreadBadgeCount: Int = 0
    var hasCriticalAlert: Bool = false
    var hasPendingDecision: Bool = false
    var onOpenProjectSheet: (() -> Void)? = nil
    var onOpenNotificationCenter: (() -> Void)? = nil

    init(
        store: MobileSyncStore,
        unreadBadgeCount: Int = 0,
        hasCriticalAlert: Bool = false,
        hasPendingDecision: Bool = false,
        onOpenProjectSheet: (() -> Void)? = nil,
        onOpenNotificationCenter: (() -> Void)? = nil
    ) {
        self.store = store
        self._notifCenter = ObservedObject(wrappedValue: store.notificationCenter)
        self.unreadBadgeCount = unreadBadgeCount
        self.hasCriticalAlert = hasCriticalAlert
        self.hasPendingDecision = hasPendingDecision
        self.onOpenProjectSheet = onOpenProjectSheet
        self.onOpenNotificationCenter = onOpenNotificationCenter
    }

    private var activeProjectDisplay: String {
        if let active = store.state.projects.first(where: { $0.is_selected }) {
            return active.name
        }
        if !store.state.active_project_name.isEmpty {
            return store.state.active_project_name
        }
        return "Chưa chọn dự án"
    }

    private var effectiveUnreadCount: Int {
        if unreadBadgeCount > 0 { return unreadBadgeCount }
        let approvalSum = store.state.slots.reduce(0) { $0 + $1.pending_approval_count }
        let scopePending = store.state.workflows.original_steps.filter {
            $0.scope_expansion?.status == "pending"
        }.count
        let groupPlans = store.state.group_messages.compactMap { $0.plan_card }.filter { $0.linked_task_id.isEmpty }.count
        let codexPlans = (store.state.slots.first(where: { $0.slot_id == "codex" })?.messages ?? [])
            .compactMap { $0.plan_card }
            .filter { $0.linked_task_id.isEmpty }
            .count
        let statePending = approvalSum + scopePending + max(groupPlans, codexPlans)
        return max(notifCenter.badgeCountForHeader, statePending)
    }

    var body: some View {
        let conn = BridgeTheme.connectionPalette(store.connectionBadge)

        HStack(spacing: 10) {
            // Left: Project Switcher Pill
            Button {
                BridgeTheme.tapLight()
                if let onOpenProjectSheet {
                    onOpenProjectSheet()
                } else {
                    store.showProjectSelectorSheet = true
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(BridgeTheme.primaryBlue)
                    Text("Dự án: \(activeProjectDisplay)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(BridgeTheme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(BridgeTheme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(BridgeTheme.bgSubtle)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .layoutPriority(0)

            Spacer(minLength: 4)

            // Center-Right: Accurate Connection Status Pill (no raw seq#)
            HStack(spacing: 5) {
                Circle()
                    .fill(conn.dot)
                    .frame(width: 7, height: 7)
                Text(conn.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(conn.fg)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(conn.bg))
            .overlay(Capsule().stroke(conn.border, lineWidth: 1))
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)

            // Far Right: 4-State Notification Bell Button (>= 44x44pt)
            NotificationBellButton(
                unreadCount: effectiveUnreadCount,
                hasCriticalAlert: hasCriticalAlert || notifCenter.hasCriticalUnread || (store.state.slots.contains { !$0.error.isEmpty }),
                hasPendingDecision: hasPendingDecision || notifCenter.pendingActionCount > 0 || effectiveUnreadCount > 0,
                onTap: {
                    BridgeTheme.tapLight()
                    if let onOpenNotificationCenter {
                        onOpenNotificationCenter()
                    } else {
                        store.showNotificationCenterSheet = true
                    }
                }
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(BridgeTheme.bgSurface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(BridgeTheme.borderSubtle)
                .frame(height: 1)
        }
    }
}

struct NotificationBellButton: View {
    let unreadCount: Int
    let hasCriticalAlert: Bool
    let hasPendingDecision: Bool
    let onTap: () -> Void

    private var iconName: String {
        if hasCriticalAlert { return "bell.badge.fill" }
        if unreadCount > 0 || hasPendingDecision { return "bell.fill" }
        return "bell"
    }

    private var tintColor: Color {
        if hasCriticalAlert { return BridgeTheme.dangerRed }
        if unreadCount > 0 || hasPendingDecision { return BridgeTheme.primaryBlue }
        return BridgeTheme.textSecondary
    }

    private var badgeColor: Color {
        hasCriticalAlert ? BridgeTheme.dangerRed : BridgeTheme.amber
    }

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: iconName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(tintColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())

                if unreadCount > 0 {
                    Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, unreadCount > 9 ? 5 : 4)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(badgeColor))
                        .overlay(Capsule().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: -4, y: 6)
                } else if hasCriticalAlert || hasPendingDecision {
                    Circle()
                        .fill(badgeColor)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: -8, y: 9)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(unreadCount > 0 ? "Thông báo, \(unreadCount) chưa xử lý" : "Thông báo")
    }
}

struct BridgeSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(BridgeTheme.textMuted)
            TextField(placeholder, text: $text)
                .font(.system(size: 14))
                .foregroundColor(BridgeTheme.textPrimary)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(BridgeTheme.textMuted)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(BridgeTheme.bgSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
        )
    }
}

struct SlotIdentityChip: View {
    let slotId: String
    var displayName: String? = nil
    var showRole: Bool = false

    var body: some View {
        let meta = BridgeTheme.slotIdentity(slotId, displayName: displayName)
        HStack(spacing: 5) {
            Image(systemName: meta.symbol)
                .font(.system(size: 11, weight: .semibold))
            Text("\(meta.shortName) · Slot \(meta.slotNumber)")
                .font(.system(size: 12, weight: .semibold))
            if showRole {
                Text("· \(meta.roleLabel)")
                    .font(.system(size: 11, weight: .medium))
                    .opacity(0.85)
            }
        }
        .foregroundColor(meta.fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(meta.bg))
        .overlay(Capsule().stroke(meta.border, lineWidth: 1))
    }
}

struct BridgeEmptyStateCard: View {
    let icon: String
    let title: String
    let message: String
    var actionLabel: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        BridgeCard(background: BridgeTheme.bgSurface) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundColor(BridgeTheme.textMuted)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(BridgeTheme.textPrimary)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(BridgeTheme.textSecondary)
                    .multilineTextAlignment(.center)
                if let actionLabel, let onAction {
                    Button(action: onAction) {
                        Text(actionLabel)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(BridgeTheme.primaryBlue)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(BridgeTheme.primaryBlueSoft))
                            .overlay(Capsule().stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }
}
