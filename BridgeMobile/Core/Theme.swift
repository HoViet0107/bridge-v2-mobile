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
        case "agent6":
            return (Color(red: 8 / 255, green: 145 / 255, blue: 178 / 255),
                    Color(red: 236 / 255, green: 254 / 255, blue: 255 / 255),
                    Color(red: 165 / 255, green: 243 / 255, blue: 252 / 255))
        default:
            return (purple, purpleSoft, Color(red: 221 / 255, green: 214 / 255, blue: 254 / 255))
        }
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
    @ViewBuilder let content: () -> Content

    init(padding: CGFloat = 14, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BridgeTheme.bgSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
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
                    .lineLimit(1)
            }
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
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
