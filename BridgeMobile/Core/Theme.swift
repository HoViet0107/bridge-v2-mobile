import SwiftUI
import UIKit

enum BridgeTheme {
    // Crisp Approved Light Theme Palette (1:1 with Windows PC Slint UI)
    static let bgShell = Color(red: 248 / 255, green: 250 / 255, blue: 252 / 255)      // #F8FAFC
    static let bgSurface = Color.white                                                   // #FFFFFF
    static let bgSubtle = Color(red: 241 / 255, green: 245 / 255, blue: 249 / 255)      // #F1F5F9
    static let borderSubtle = Color(red: 226 / 255, green: 232 / 255, blue: 240 / 255)  // #E2E8F0
    static let borderStrong = Color(red: 203 / 255, green: 213 / 255, blue: 225 / 255)  // #CBD5E1

    static let textPrimary = Color(red: 15 / 255, green: 23 / 255, blue: 42 / 255)      // #0F172A
    static let textSecondary = Color(red: 71 / 255, green: 85 / 255, blue: 105 / 255)   // #475569
    static let textMuted = Color(red: 100 / 255, green: 116 / 255, blue: 139 / 255)     // #64748B

    static let primaryBlue = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)     // #2563EB
    static let primaryBlueSoft = Color(red: 239 / 255, green: 246 / 255, blue: 255 / 255) // #EFF6FF
    static let primaryBlueBorder = Color(red: 191 / 255, green: 219 / 255, blue: 254 / 255)

    static let emerald = Color(red: 22 / 255, green: 163 / 255, blue: 74 / 255)         // #16A34A
    static let emeraldSoft = Color(red: 240 / 255, green: 253 / 255, blue: 244 / 255)   // #F0FDF4
    static let emeraldBorder = Color(red: 187 / 255, green: 247 / 255, blue: 208 / 255)

    static let amber = Color(red: 217 / 255, green: 119 / 255, blue: 6 / 255)           // #D97706
    static let amberSoft = Color(red: 254 / 255, green: 243 / 255, blue: 199 / 255)     // #FEF3C7
    static let amberBorder = Color(red: 253 / 255, green: 230 / 255, blue: 138 / 255)

    static let dangerRed = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)       // #DC2626
    static let dangerSoft = Color(red: 254 / 255, green: 242 / 255, blue: 242 / 255)    // #FEF2F2
    static let dangerBorder = Color(red: 254 / 255, green: 202 / 255, blue: 202 / 255)

    static let purple = Color(red: 124 / 255, green: 58 / 255, blue: 237 / 255)
    static let purpleSoft = Color(red: 245 / 255, green: 243 / 255, blue: 255 / 255)

    static let bgCanvas = Color(red: 247 / 255, green: 248 / 255, blue: 250 / 255)   // #F7F8FA

    struct SlotIdentity {
        let slotId: String
        let slotNumber: String
        let shortName: String
        let symbol: String
        let roleLabel: String
        let isWorkflowOnly: Bool
        let fg: Color
        let bg: Color
        let border: Color
    }

    static func slotIdentity(_ slotId: String, displayName: String? = nil, roleLabel: String? = nil) -> SlotIdentity {
        let key = slotId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let colors = slotAccent(key)
        switch key {
        case "codex":
            return SlotIdentity(
                slotId: "codex",
                slotNumber: "01",
                shortName: displayName?.isEmpty == false ? displayName! : "Codex",
                symbol: "sparkles",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Điều phối & Lập kế hoạch",
                isWorkflowOnly: false,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        case "hydrogen":
            return SlotIdentity(
                slotId: "hydrogen",
                slotNumber: "02",
                shortName: displayName?.isEmpty == false ? displayName! : "Hydrogen",
                symbol: "magnifyingglass.circle.fill",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Khảo sát & Tổng hợp",
                isWorkflowOnly: false,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        case "neon":
            return SlotIdentity(
                slotId: "neon",
                slotNumber: "03",
                shortName: displayName?.isEmpty == false ? displayName! : "Neon",
                symbol: "bolt.circle.fill",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Thực thi & Sửa lỗi",
                isWorkflowOnly: false,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        case "carbon":
            return SlotIdentity(
                slotId: "carbon",
                slotNumber: "04",
                shortName: displayName?.isEmpty == false ? displayName! : "Carbon",
                symbol: "checkmark.shield.fill",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Kiểm chứng độc lập",
                isWorkflowOnly: false,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        case "agent6", "agent_6", "agent-6", "helium":
            return SlotIdentity(
                slotId: "agent6",
                slotNumber: "06",
                shortName: displayName?.isEmpty == false ? displayName! : "Helium",
                symbol: "atom",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Khảo sát & Phụ trợ (Gemini Helium)",
                isWorkflowOnly: true,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        case "neon_orchestrator", "neon-orchestrator", "neon_orch":
            return SlotIdentity(
                slotId: "neon_orchestrator",
                slotNumber: "07",
                shortName: displayName?.isEmpty == false ? displayName! : "Neon Orchestrator",
                symbol: "wrench.and.screwdriver.fill",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Phục hồi môi trường, build & sửa lỗi",
                isWorkflowOnly: true,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        case "carbon_orchestrator", "carbon-orchestrator", "carbon_orch":
            return SlotIdentity(
                slotId: "carbon_orchestrator",
                slotNumber: "08",
                shortName: displayName?.isEmpty == false ? displayName! : "Carbon Orchestrator",
                symbol: "checkmark.seal.fill",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Kiểm chứng thực tế GUI/WAV & bằng chứng",
                isWorkflowOnly: true,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        default:
            return SlotIdentity(
                slotId: key.isEmpty ? "flexible" : key,
                slotNumber: "05",
                shortName: displayName?.isEmpty == false ? displayName! : "Agent Con",
                symbol: "square.stack.3d.up.fill",
                roleLabel: roleLabel?.isEmpty == false ? roleLabel! : "Nhiệm vụ linh hoạt",
                isWorkflowOnly: false,
                fg: colors.fg, bg: colors.bg, border: colors.border
            )
        }
    }

    static func slotAccent(_ slotId: String) -> (fg: Color, bg: Color, border: Color) {
        switch slotId.lowercased() {
        case "codex":
            return (primaryBlue, primaryBlueSoft, primaryBlueBorder)
        case "hydrogen":
            return (Color(red: 8 / 255, green: 145 / 255, blue: 178 / 255),
                    Color(red: 236 / 255, green: 254 / 255, blue: 255 / 255),
                    Color(red: 165 / 255, green: 243 / 255, blue: 252 / 255))
        case "neon":
            return (amber, amberSoft, amberBorder)
        case "carbon":
            return (emerald, emeraldSoft, emeraldBorder)
        case "agent6", "agent_6", "agent-6":
            return (Color(red: 71 / 255, green: 85 / 255, blue: 105 / 255),
                    Color(red: 241 / 255, green: 245 / 255, blue: 249 / 255),
                    Color(red: 203 / 255, green: 213 / 255, blue: 225 / 255))
        case "neon_orchestrator", "neon-orchestrator", "neon_orch",
             "carbon_orchestrator", "carbon-orchestrator", "carbon_orch":
            return (Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255),
                    Color(red: 204 / 255, green: 251 / 255, blue: 241 / 255),
                    Color(red: 153 / 255, green: 246 / 255, blue: 228 / 255))
        default:
            return (purple, purpleSoft, Color(red: 221 / 255, green: 214 / 255, blue: 254 / 255))
        }
    }

    // Domain 1: Work Status (Strict rule: Green is reserved ONLY for final user_accepted / verified done step; active workflows needing user action stay Amber)
    static func workStatusPalette(state: String, userAccepted: Bool = false) -> (fg: Color, bg: Color, border: Color) {
        if userAccepted {
            return (emerald, emeraldSoft, emeraldBorder)
        }
        let s = state.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch s {
        case "user_accepted", "accepted_user", "verified_pass":
            return (emerald, emeraldSoft, emeraldBorder)
        case "failed", "error", "rejected":
            return (dangerRed, dangerSoft, dangerBorder)
        case "paused", "blocked", "needs_action", "awaiting_user", "awaiting_scope", "needs_recheck":
            return (amber, amberSoft, amberBorder)
        case "running", "in_progress", "active", "ready":
            return (primaryBlue, primaryBlueSoft, primaryBlueBorder)
        default:
            return (textSecondary, bgSubtle, borderSubtle)
        }
    }

    // Domain 2: Connection Status (tailscale / LAN / reconnect)
    static func connectionPalette(_ badge: MobileSyncStore.ConnectionBadgeState) -> (fg: Color, bg: Color, border: Color, label: String, dot: Color) {
        switch badge {
        case .connected(let latencyMs):
            let suffix = latencyMs > 0 ? " · \(latencyMs)ms" : ""
            return (emerald, emeraldSoft, emeraldBorder, "Đã kết nối\(suffix)", emerald)
        case .connecting:
            return (amber, amberSoft, amberBorder, "Đang kết nối...", amber)
        case .reconnecting:
            return (dangerRed, dangerSoft, dangerBorder, "Đang nối lại...", dangerRed)
        case .unpaired:
            return (textSecondary, bgSubtle, borderSubtle, "Chưa ghép nối", textMuted)
        }
    }

    // Domain 3: Document Validity (.bridge/ artifacts)
    static func artifactValidityPalette(_ validityStatus: String) -> (fg: Color, bg: Color, border: Color, label: String) {
        let v = validityStatus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if v.contains("hết hạn") || v.contains("expired") || v.contains("invalid") || v.contains("lỗi") || v.contains("stale") {
            return (dangerRed, dangerSoft, dangerBorder, validityStatus.isEmpty ? "Hết hiệu lực" : validityStatus)
        }
        if v.contains("cập nhật") || v.contains("update") || v.contains("pending") || v.contains("chờ") || v.contains("draft") || v.contains("tạm") {
            return (amber, amberSoft, amberBorder, validityStatus.isEmpty ? "Chờ cập nhật" : validityStatus)
        }
        if v.contains("hợp lệ") || v.contains("valid") || v.contains("active") || v.contains("pass") {
            return (emerald, emeraldSoft, emeraldBorder, validityStatus)
        }
        return (textSecondary, bgSubtle, borderSubtle, validityStatus.isEmpty ? "Chưa xác định" : validityStatus)
    }

    static func toneColors(_ tone: String) -> (fg: Color, bg: Color, border: Color) {
        switch tone.lowercased() {
        case "green", "emerald", "completed", "connected":
            return (emerald, emeraldSoft, emeraldBorder)
        case "blue", "running", "active":
            return (primaryBlue, primaryBlueSoft, primaryBlueBorder)
        case "amber", "warning", "paused", "blocked":
            return (amber, amberSoft, amberBorder)
        case "red", "danger", "failed", "error":
            return (dangerRed, dangerSoft, dangerBorder)
        default:
            return (textSecondary, bgSubtle, borderSubtle)
        }
    }
    static func tapLight() { Haptics.tapLight() }
    static func notifySuccess() { Haptics.notifySuccess() }
    static func notifyWarning() { Haptics.notifyWarning() }
}

enum Haptics {
    static func tapLight() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.impactOccurred()
    }

    static func notifySuccess() {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(.success)
    }

    static func notifyWarning() {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(.warning)
    }
}

struct BridgeCard<Content: View>: View {
    let padding: CGFloat
    let background: Color
    let border: Color
    @ViewBuilder let content: () -> Content

    init(
        padding: CGFloat = 14,
        background: Color = BridgeTheme.bgSurface,
        border: Color = BridgeTheme.borderSubtle,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.background = background
        self.border = border
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
    }
}

struct StatusPill: View {
    let text: String
    var tone: String = "gray"
    var showDot: Bool = true

    var body: some View {
        let palette = BridgeTheme.toneColors(tone)
        HStack(spacing: 5) {
            if showDot {
                Circle()
                    .fill(palette.fg)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(palette.bg)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(palette.border, lineWidth: 1))
    }
}

/// Stage 4A Parity on iPhone 13: Universal `< 16ms` Busy-Lock Button with optional paired red `⏹ Hủy` button.
struct BusyActionButton: View {
    enum StyleKind {
        case primaryBlue
        case emerald
        case amber
        case danger
        case outline
    }

    let title: String
    var busyTitle: String = "Đang xử lý..."
    var icon: String? = nil
    var style: StyleKind = .primaryBlue
    var isBusy: Bool = false
    var isEnabled: Bool = true
    var fullWidth: Bool = false
    let action: () -> Void

    init(
        title: String,
        busyTitle: String = "Đang xử lý...",
        icon: String? = nil,
        style: StyleKind = .primaryBlue,
        isBusy: Bool = false,
        isEnabled: Bool = true,
        fullWidth: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.busyTitle = busyTitle
        self.icon = icon
        self.style = style
        self.isBusy = isBusy
        self.isEnabled = isEnabled
        self.fullWidth = fullWidth
        self.action = action
    }

    init(
        title: String,
        systemImage: String?,
        isBusy: Bool = false,
        tint: Color,
        fullWidth: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.busyTitle = "Đang xử lý..."
        self.icon = systemImage
        if tint == BridgeTheme.emerald {
            self.style = .emerald
        } else if tint == BridgeTheme.amber {
            self.style = .amber
        } else if tint == BridgeTheme.dangerRed {
            self.style = .danger
        } else if tint == BridgeTheme.textSecondary {
            self.style = .outline
        } else {
            self.style = .primaryBlue
        }
        self.isBusy = isBusy
        self.isEnabled = true
        self.fullWidth = fullWidth
        self.action = action
    }

    var body: some View {
        Button {
            guard isEnabled && !isBusy else { return }
            Haptics.tapLight()
            action()
        } label: {
            HStack(spacing: 6) {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .tint(foregroundColor)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .semibold))
                }
                Text(isBusy ? busyTitle : title)
                    .font(.system(size: 13, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 42)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(foregroundColor)
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(borderColor, lineWidth: style == .outline ? 1 : 0)
            )
            .opacity((isEnabled && !isBusy) ? 1.0 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isBusy)
    }

    private var foregroundColor: Color {
        switch style {
        case .outline:
            return BridgeTheme.textPrimary
        default:
            return .white
        }
    }

    private var backgroundColor: Color {
        if isBusy && style != .outline {
            return Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255)
        }
        switch style {
        case .primaryBlue: return BridgeTheme.primaryBlue
        case .emerald: return BridgeTheme.emerald
        case .amber: return BridgeTheme.amber
        case .danger: return BridgeTheme.dangerRed
        case .outline: return BridgeTheme.bgSurface
        }
    }

    private var borderColor: Color {
        style == .outline ? BridgeTheme.borderStrong : .clear
    }
}
