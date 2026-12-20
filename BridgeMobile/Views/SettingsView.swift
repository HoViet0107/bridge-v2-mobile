import SwiftUI
import UIKit

/// Complete 9-Category iOS Settings Suite (`Bảng 5` -> `Bảng 9`), 1:1 synchronized with Windows PC SQLite `app_settings` & `shared_budgets`.
struct SettingsView: View {
    @ObservedObject var store: MobileSyncStore

    var body: some View {
        let conn = BridgeTheme.connectionPalette(store.connectionBadge)

        NavigationStack {
            VStack(spacing: 0) {
                TopSyncHeaderBar(store: store)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Cài đặt")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(BridgeTheme.textPrimary)
                                Text("Đồng bộ 1:1 với Bridge V2 trên Windows PC")
                                    .font(.system(size: 13))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            }
                            Spacer()
                        }

                        // Fixed P0 A17: Real Connection Status Card using ConnectionBadgeState (never fake green!)
                        BridgeCard(background: BridgeTheme.bgSurface, border: conn.border) {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(conn.bg)
                                    .frame(width: 44, height: 44)
                                    .overlay(
                                        Image(systemName: store.endpoint == nil ? "qrcode.viewfinder" : "desktopcomputer")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundColor(conn.fg)
                                    )

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Máy chủ PC: \(store.endpoint?.pcName ?? store.state.pc_name)")
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                    HStack(spacing: 5) {
                                        Circle().fill(conn.dot).frame(width: 7, height: 7)
                                        Text(store.endpoint.map { "\(conn.label) · \($0.displayEndpoint)" } ?? conn.label)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(conn.fg)
                                    }
                                }

                                Spacer(minLength: 4)

                                Button {
                                    BridgeTheme.tapLight()
                                    store.showPairingSheet = true
                                } label: {
                                    Text(store.endpoint == nil ? "Quét QR" : "Đổi QR")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .frame(minHeight: 36)
                                        .background(Capsule().fill(BridgeTheme.primaryBlue))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Section 1: Kết nối & Chung (19)
                        settingsSectionCard(title: "Kết nối & Tùy chỉnh chung") {
                            settingsNavRow(
                                index: 1,
                                icon: "gearshape",
                                tint: BridgeTheme.textSecondary,
                                title: "1. Tổng quan",
                                subtitle: "Giao diện Sáng, Tiếng Việt, Âm báo",
                                destination: Settings01GeneralView(store: store)
                            )
                            Divider().padding(.leading, 48)
                            settingsNavRow(
                                index: 10,
                                icon: "bell.badge",
                                tint: BridgeTheme.primaryBlue,
                                title: "Thông báo & Giờ yên tĩnh",
                                subtitle: "Phân loại N1–N4, Lịch im lặng 23:00–07:00",
                                destination: NotificationDetailedSettingsView(store: store)
                            )
                            Divider().padding(.leading, 48)
                            settingsNavRow(
                                index: 2,
                                icon: "arrow.triangle.2.circlepath.circle",
                                tint: BridgeTheme.primaryBlue,
                                title: "2. Kết nối & Đồng bộ",
                                subtitle: "Cloudflare Tunnel (HTTPS) / Tailscale, Thông báo đẩy",
                                destination: Settings02ConnectionsView(store: store)
                            )
                            Divider().padding(.leading, 48)
                            settingsNavRow(
                                index: 6,
                                icon: "folder",
                                tint: BridgeTheme.primaryBlue,
                                title: "6. Không gian làm việc",
                                subtitle: "Dự án PC & SQLite WAL",
                                destination: Settings06WorkspaceView(store: store)
                            )
                        }

                        // Section 2: Agent & Quy trình (Fixed A13: 6 Slot)
                        settingsSectionCard(title: "Đặc vụ, Quy trình & Thành phẩm") {
                            settingsNavRow(
                                index: 3,
                                icon: "cpu",
                                tint: BridgeTheme.primaryBlue,
                                title: "3. Đặc vụ (6 Slot)",
                                subtitle: "Codex, Hydrogen, Neon, Carbon, Con & Agent 6",
                                destination: Settings03AgentsView(store: store)
                            )
                            Divider().padding(.leading, 48)
                            settingsNavRow(
                                index: 4,
                                icon: "point.3.connected.trianglepath.dotted",
                                tint: BridgeTheme.primaryBlue,
                                title: "4. Quy trình",
                                subtitle: "Giới hạn \(store.state.settings.evidence_handover_max_bytes) B, Ngưỡng tái đánh giá",
                                destination: Settings04WorkflowView(store: store)
                            )
                            Divider().padding(.leading, 48)
                            settingsNavRow(
                                index: 5,
                                icon: "shippingbox",
                                tint: BridgeTheme.amber,
                                title: "5. Thành phẩm (.bridge)",
                                subtitle: "Thư mục kế hoạch & .gitignore",
                                destination: Settings05ArtifactsView(store: store)
                            )
                        }

                        // Section 3: An toàn, Ngân sách & Hệ thống
                        settingsSectionCard(title: "An toàn, Ngân sách & Hệ thống") {
                            settingsNavRow(
                                index: 7,
                                icon: "gauge.with.dots.needle.67percent",
                                tint: BridgeTheme.amber,
                                title: "7. Thực thi & Ngân sách",
                                subtitle: "Trần dùng chung 5 / 5 / 3 / 3 / 2",
                                destination: Settings07ExecutionView(store: store)
                            )
                            Divider().padding(.leading, 48)
                            settingsNavRow(
                                index: 8,
                                icon: "lock.shield",
                                tint: BridgeTheme.amber,
                                title: "8. Bảo mật & VCP",
                                subtitle: "Phân quyền DA0–DA4, Khóa SoD",
                                destination: Settings08SecurityView(store: store)
                            )
                            Divider().padding(.leading, 48)
                            settingsNavRow(
                                index: 9,
                                icon: "wrench.and.screwdriver",
                                tint: BridgeTheme.textSecondary,
                                title: "9. Nâng cao & Khóa cứng",
                                subtitle: "Nhật ký \(store.state.settings.max_retained_journal_rows) dòng, 5 nhóm bất biến",
                                destination: Settings09AdvancedView(store: store)
                            )
                        }
                    }
                    .padding(14)
                }
                .background(BridgeTheme.bgCanvas)
                .refreshable {
                    await store.forceFullRefresh()
                }
            }
            .navigationBarHidden(true)
        }
    }

    private func settingsSectionCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(BridgeTheme.textSecondary)
                .padding(.horizontal, 2)

            VStack(spacing: 0) {
                content()
            }
            .background(BridgeTheme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
            )
        }
    }

    private func settingsNavRow<Dest: View>(
        index: Int,
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        destination: Dest
    ) -> some View {
        NavigationLink(destination: destination.toolbar(.hidden, for: .tabBar)) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(BridgeTheme.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(BridgeTheme.textMuted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 1/9 Tổng quan (`Bảng 5 - Phải`)

struct Settings01GeneralView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var localToastSecs: Int = 6
    @State private var localTranslatorSecs: Int = 180

    var body: some View {
        let cfg = store.state.settings
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("Giao diện & Ngôn ngữ")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    HStack {
                        Text("Chế độ hiển thị:")
                            .font(.system(size: 13.5))
                        Spacer()
                        Text("Sáng (Mặc định)")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(BridgeTheme.textSecondary)
                    }

                    HStack {
                        Text("Ngôn ngữ:")
                            .font(.system(size: 13.5))
                        Spacer()
                        Menu {
                            Button("Tiếng Việt (Mặc định)") {
                                store.dispatchCommand(
                                    busyKey: "set_lang",
                                    action: "update_app_setting",
                                    payload: ["key": .string("language"), "value": .string("vi")]
                                )
                            }
                            Button("English") {
                                store.dispatchCommand(
                                    busyKey: "set_lang",
                                    action: "update_app_setting",
                                    payload: ["key": .string("language"), "value": .string("en")]
                                )
                            }
                        } label: {
                            Text(cfg.language == "en" ? "English ▾" : "Tiếng Việt ▾")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.primaryBlue)
                        }
                    }
                }

                BridgeCard {
                    Text("Thông báo & Phản hồi")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    Toggle(isOn: Binding(
                        get: { cfg.mobile_ntfy_enabled },
                        set: { val in
                            store.dispatchCommand(
                                busyKey: "set_ntfy_on",
                                action: "update_app_setting",
                                payload: ["key": .string("mobile_ntfy_enabled"), "value": .string(val ? "true" : "false")]
                            )
                        }
                    )) {
                        Text("Thông báo màn hình khóa tức thời (< 0,5s)")
                            .font(.system(size: 13.5))
                    }
                    .tint(BridgeTheme.emerald)

                    Toggle(isOn: Binding(
                        get: { cfg.sound_notifications_enabled },
                        set: { val in
                            store.dispatchCommand(
                                busyKey: "set_sound_on",
                                action: "update_app_setting",
                                payload: ["key": .string("sound_notifications_enabled"), "value": .string(val ? "true" : "false")]
                            )
                        }
                    )) {
                        Text("Âm thanh & Rung Haptic khi hoàn tất")
                            .font(.system(size: 13.5))
                    }
                    .tint(BridgeTheme.emerald)
                }

                BridgeCard {
                    Text("Thông số Thời gian (Lưu SQLite)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    Stepper(value: $localToastSecs, in: 2...30, step: 1) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Thời lượng hiện thông báo: \(localToastSecs) giây")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("Mặc định: 6s (Phạm vi 2–30s)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                    }
                    .onChange(of: localToastSecs) { newVal in
                        if newVal != cfg.toast_duration_secs {
                            commitIntConstant("toast_duration_secs", newVal)
                        }
                    }

                    Divider()

                    Stepper(value: $localTranslatorSecs, in: 30...1800, step: 30) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tự đóng phiên dịch ngầm khi nghỉ: \(localTranslatorSecs) giây")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("Mặc định: 180s (Phạm vi 30–1.800s)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                    }
                    .onChange(of: localTranslatorSecs) { newVal in
                        if newVal != cfg.translator_idle_timeout_secs {
                            commitIntConstant("translator_idle_timeout_secs", newVal)
                        }
                    }

                    if !cfg.warning_text.isEmpty {
                        Text("⚠️ \(cfg.warning_text)")
                            .font(.system(size: 12))
                            .foregroundStyle(BridgeTheme.amber)
                    }

                    BusyActionButton(
                        title: "Khôi phục mặc định",
                        style: .outline,
                        isBusy: store.isActionBusy("reset_gen_defaults"),
                        fullWidth: true
                    ) {
                        store.dispatchCommand(busyKey: "reset_gen_defaults", action: "reset_settings_default")
                    }
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .navigationTitle("1. Tổng quan")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            localToastSecs = cfg.toast_duration_secs
            localTranslatorSecs = cfg.translator_idle_timeout_secs
        }
        .onChange(of: cfg.toast_duration_secs) { v in
            localToastSecs = v
        }
        .onChange(of: cfg.translator_idle_timeout_secs) { v in
            localTranslatorSecs = v
        }
    }

    private func commitIntConstant(_ key: String, _ val: Int) {
        store.dispatchCommand(
            busyKey: "const_\(key)",
            action: "commit_tunable_constant",
            payload: ["key": .string(key), "value": .string(String(val))]
        )
    }
}

// MARK: - 2/9 Kết nối & Đồng bộ (`Bảng 6 - Trái`)

struct Settings02ConnectionsView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var topicInput: String = ""

    var body: some View {
        let cfg = store.state.settings
        let q = store.state.quotas

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    let isCf = store.endpoint?.isCloudflare == true
                    Text(isCf ? "Ghép đôi PC qua Cloudflare Tunnel (Không cần VPN)" : "Ghép đôi PC qua Tailscale")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    if let ep = store.endpoint {
                        Text(isCf ? "Đường hầm: \(ep.displayEndpoint)" : "IP: \(ep.displayEndpoint)")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(BridgeTheme.textSecondary)

                        if case .connected(let ms) = store.connectionBadge {
                            Text("● Đã kết nối · Độ trễ \(ms)ms")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.emerald)
                        } else {
                            Text(isCf ? "● Đang tự động tìm & nối lại Cloudflare Tunnel" : "● Đang tự động duy trì đường hầm Tailscale")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.amber)
                        }
                    } else {
                        Text("Chưa ghép đôi với máy tính Windows PC.")
                            .font(.system(size: 13))
                            .foregroundStyle(BridgeTheme.textSecondary)
                    }

                    HStack(spacing: 8) {
                        BusyActionButton(
                            title: "Quét lại QR",
                            style: .outline,
                            fullWidth: true
                        ) {
                            store.showPairingSheet = true
                        }

                        if store.endpoint != nil {
                            BusyActionButton(
                                title: "Thu hồi thiết bị",
                                busyTitle: "Đang thu hồi...",
                                style: .danger,
                                isBusy: store.isActionBusy("revoke_self"),
                                fullWidth: true
                            ) {
                                store.revokeAndUnpairDevice()
                            }
                        }
                    }
                }

                BridgeCard {
                    Text("Thông báo Đẩy (< 0,5s · ntfy APNs)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    let topic = cfg.mobile_ntfy_topic.isEmpty ? (store.endpoint?.ntfyTopic ?? "") : cfg.mobile_ntfy_topic
                    HStack {
                        Text("Kênh bảo mật: \(topic.isEmpty ? "(Tự sinh khi bật trên PC)" : topic)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(BridgeTheme.textSecondary)
                            .lineLimit(1)
                        Spacer()
                        if !topic.isEmpty {
                            Button("Chép") {
                                store.copyToClipboard(topic)
                            }
                            .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    Text("Deep Link: bridgemobile://open")
                        .font(.system(size: 12))
                        .foregroundStyle(BridgeTheme.textMuted)

                    BusyActionButton(
                        title: "🔔 Gửi thông báo thử (< 0,5s)",
                        busyTitle: "Đang bắn Push...",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("test_push"),
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "test_push",
                            action: "test_mobile_push",
                            successToast: "Đã gửi thông báo đẩy thử nghiệm tới kênh ntfy!"
                        )
                    }
                }

                BridgeCard {
                    Text("Chứng chỉ SideStore (7 ngày)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    if let prov = store.provisioningStatus {
                        if let warn = prov.warningBannerText {
                            Text("⚠️ \(warn)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.amber)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(BridgeTheme.amberSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        } else {
                            Text("● Thời hạn chứng chỉ hiện tại: \(prov.statusSummaryText)")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(BridgeTheme.emerald)
                        }
                    }

                    Text("● Gia hạn trực tiếp trên iPhone qua Phím tắt 1 chạm (StosVPN -> SideStore -> Tailscale)")
                        .font(.system(size: 12.5))
                        .foregroundStyle(BridgeTheme.emerald)

                    BusyActionButton(
                        title: "↻ Gia hạn 7 ngày trên iPhone",
                        style: .outline,
                        fullWidth: true
                    ) {
                        // Launches user's 1-tap iOS Shortcut "Gia hạn Bridge", falling back to SideStore URL scheme
                        if let shortcutURL = URL(string: "shortcuts://run-shortcut?name=Gia%20h%E1%BA%A1n%20Bridge"),
                           UIApplication.shared.canOpenURL(shortcutURL) {
                            UIApplication.shared.open(shortcutURL)
                        } else if let sideStoreURL = URL(string: "sidestore://") {
                            UIApplication.shared.open(sideStoreURL)
                        } else {
                            store.showToast("Hãy tạo Phím tắt 'Gia hạn Bridge' theo hướng dẫn cài đặt SideStore.", tone: "blue")
                        }
                    }
                }

                BridgeCard {
                    HStack {
                        Text("Hạn mức Gói AI & CLI trên PC")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(BridgeTheme.textPrimary)
                        Spacer()
                        Button("↻ Làm mới") {
                            store.dispatchCommand(busyKey: "ref_q_02", action: "refresh_quotas")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .disabled(store.isActionBusy("ref_q_02"))
                    }

                    HStack {
                        Text("Codex Pro")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(q.codex_5h_pct >= 0 ? "5h: \(q.codex_5h_pct)% · Tuần: \(max(0, q.codex_wk_pct))%" : q.codex_summary)
                            .font(.system(size: 12.5))
                            .foregroundStyle(BridgeTheme.textSecondary)
                    }

                    HStack {
                        Text("Google AI Ultra")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(q.agy_5h_pct >= 0 ? "5h: \(q.agy_5h_pct)% · Tuần: \(max(0, q.agy_wk_pct))%" : q.agy_summary)
                            .font(.system(size: 12.5))
                            .foregroundStyle(BridgeTheme.textSecondary)
                    }
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .navigationTitle("2. Kết nối & Đồng bộ")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3/9 Đặc vụ (6 Slot) (`Bảng 6 - Phải`)

struct Settings03AgentsView: View {
    @ObservedObject var store: MobileSyncStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("Danh sách 6 Slot (5 Slot chính + Agent 6 ngoài luồng)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    if store.state.slots.isEmpty {
                        Text("01 Codex (Điều phối) · 02 Hydrogen (Khảo sát) · 03 Neon (Thực thi) · 04 Carbon (Kiểm chứng) · 05 Flex (Dự phòng)")
                            .font(.system(size: 12.5))
                            .foregroundStyle(BridgeTheme.textSecondary)
                    } else {
                        ForEach(store.state.slots) { slot in
                            HStack {
                                Text("\(slot.slot_number)  \(slot.display_name)")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                Spacer()
                                Text("\(slot.role_label) · ")
                                    .font(.system(size: 12))
                                    .foregroundStyle(BridgeTheme.textMuted)
                                StatusPill(
                                    text: slot.is_connected ? "Đã kết nối" : "Ngắt kết nối",
                                    tone: slot.is_connected ? "green" : "gray"
                                )
                            }
                            if slot.slot_id != "flexible" {
                                Divider()
                            }
                        }
                    }
                }

                BridgeCard {
                    Text("Điều phối Tự động (Khóa chọn tay)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    routingRow("CX1", "fast / low (Tác vụ nhỏ, rõ ràng)")
                    Divider()
                    routingRow("CX2", "standard / low (Tác vụ tiêu chuẩn)")
                    Divider()
                    routingRow("CX3", "standard / medium–high (Đa tệp / Phức tạp)")
                    Divider()
                    routingRow("CX4", "deep / high (Kiến trúc sâu / Leo thang sửa lỗi)")
                }

                BridgeCard {
                    Text("Phiên Dịch thuật Tách biệt")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                    Text("AGY Sidecar siêu nhẹ chuyên dịch Tiếng Việt — hoàn toàn không đụng tới ngữ cảnh hay hạn mức ngân sách 5/5/3/3/2 của 5 Slot chính.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(BridgeTheme.textSecondary)
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .navigationTitle("3. Đặc vụ (6 Slot)")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func routingRow(_ cx: String, _ desc: String) -> some View {
        HStack {
            Text(cx)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(BridgeTheme.primaryBlue)
                .frame(width: 42, alignment: .leading)
            Text("→  \(desc)")
                .font(.system(size: 12.8))
                .foregroundStyle(BridgeTheme.textSecondary)
        }
    }
}

// MARK: - 4/9 Quy trình (`Bảng 7 - Trái`)

struct Settings04WorkflowView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var bytesText: String = ""
    @State private var thresholdVal: Int = 2

    private var editedBytes: Int {
        Int(bytesText.trimmingCharacters(in: .whitespaces)) ?? store.state.settings.evidence_handover_max_bytes
    }

    private var hasNonDefaultConstant: Bool {
        editedBytes != 3600 || thresholdVal != 2
    }

    var body: some View {
        let wf = store.state.workflows

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("Chế độ Mặc định")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    HStack(spacing: 8) {
                        let isManual = wf.execution_mode == "manual"
                        let modeBusy = store.isActionBusy("set_wf_man") || store.isActionBusy("set_wf_auto")
                        BusyActionButton(
                            title: "Chạy Từng Bước",
                            style: isManual ? .primaryBlue : .outline,
                            isBusy: store.isActionBusy("set_wf_man"),
                            isEnabled: !modeBusy,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "set_wf_man",
                                action: "set_execution_mode",
                                payload: ["mode": .string("manual")]
                            )
                        }

                        BusyActionButton(
                            title: "Chạy Tự Động",
                            style: !isManual ? .primaryBlue : .outline,
                            isBusy: store.isActionBusy("set_wf_auto"),
                            isEnabled: !modeBusy,
                            fullWidth: true
                        ) {
                            store.dispatchCommand(
                                busyKey: "set_wf_auto",
                                action: "set_execution_mode",
                                payload: ["mode": .string("selected_task")]
                            )
                        }
                    }
                }

                BridgeCard {
                    Text("Hằng số Bàn giao & Tái đánh giá (Lưu SQLite)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Giới hạn bằng chứng bàn giao (bytes)")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Mặc định: 3.600 B · Phạm vi 600–24.000")
                                .font(.system(size: 11.5))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                        Spacer()
                        TextField("3600", text: $bytesText)
                            .keyboardType(.numberPad)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .multilineTextAlignment(.trailing)
                            .frame(width: 84)
                            .padding(8)
                            .background(BridgeTheme.bgSubtle)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    // Prominent Amber Risk Warning Card whenever user alters tunable constants from default!
                    if hasNonDefaultConstant || !store.state.settings.warning_text.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("⚠️ Cảnh báo thay đổi hằng số: Tăng giới hạn vượt 3.600 B có thể làm tốn thêm token ngữ cảnh của Codex ở chuỗi bước dài. Giảm quá thấp có thể cắt mất bảng kiểm chứng. Thay đổi ngưỡng tái đánh giá khỏi 2 lần có thể làm chậm phát hiện vòng lặp lỗi.")
                                .font(.system(size: 12))
                                .foregroundStyle(BridgeTheme.amber)
                        }
                        .padding(11)
                        .background(BridgeTheme.amberSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(BridgeTheme.amberBorder, lineWidth: 1)
                        )
                    }

                    Stepper(value: $thresholdVal, in: 1...6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ngưỡng thất bại yêu cầu tái đánh giá: \(thresholdVal) lần liên tiếp")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Mặc định: 2 lần · Phạm vi: 1–6")
                                .font(.system(size: 11.5))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                    }

                    BusyActionButton(
                        title: "Lưu thay đổi",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("save_wf_consts"),
                        fullWidth: true
                    ) {
                        let clampedBytes = max(600, min(24000, editedBytes))
                        bytesText = String(clampedBytes)
                        store.dispatchCommand(
                            busyKey: "save_wf_consts",
                            action: "commit_tunable_constant",
                            payload: [
                                "key": .string("evidence_handover_max_bytes"),
                                "value": .string(String(clampedBytes))
                            ]
                        ) { _ in
                            store.dispatchCommand(
                                busyKey: "save_wf_thresh",
                                action: "commit_tunable_constant",
                                payload: [
                                    "key": .string("reassessment_failure_threshold"),
                                    "value": .string(String(thresholdVal))
                                ],
                                successToast: "Đã lưu bền vững hằng số quy trình vào SQLite!"
                            )
                        }
                    }

                    BusyActionButton(
                        title: "↺ Khôi phục mặc định (3.600 B / 2 lần)",
                        style: .outline,
                        isBusy: store.isActionBusy("rst_wf_b") || store.isActionBusy("rst_wf_t"),
                        fullWidth: true
                    ) {
                        bytesText = "3600"
                        thresholdVal = 2
                        store.dispatchCommand(
                            busyKey: "rst_wf_b",
                            action: "commit_tunable_constant",
                            payload: ["key": .string("evidence_handover_max_bytes"), "value": .string("3600")]
                        ) { _ in
                            store.dispatchCommand(
                                busyKey: "rst_wf_t",
                                action: "commit_tunable_constant",
                                payload: ["key": .string("reassessment_failure_threshold"), "value": .string("2")],
                                successToast: "Đã khôi phục mặc định 3.600 B & 2 lần!"
                            )
                        }
                    }
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("4. Quy trình")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Xong") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .font(.system(size: 14, weight: .semibold))
            }
        }
        .onAppear {
            bytesText = String(store.state.settings.evidence_handover_max_bytes)
            thresholdVal = store.state.settings.reassessment_failure_threshold
        }
    }
}

// MARK: - 5/9 Thành phẩm (.bridge) (`Bảng 7 - Phải`)

struct Settings05ArtifactsView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var folderInput: String = ".bridge"

    var body: some View {
        let cfg = store.state.settings

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("Kho Lưu trữ Tài liệu Dự án")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    HStack(spacing: 8) {
                        Text("Thư mục mặc định:")
                            .font(.system(size: 13))
                        TextField(".bridge", text: $folderInput)
                            .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .padding(8)
                            .background(BridgeTheme.bgSubtle)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .onSubmit {
                                saveBridgeFolder()
                            }
                        Button(store.isActionBusy("set_br_folder") ? "..." : "Lưu") {
                            saveBridgeFolder()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(store.isActionBusy("set_br_folder"))
                    }
                    Text("plans/ · reports/ · notes/ · INDEX.md (\(cfg.exported_plans_count) hồ sơ kế hoạch)")
                        .font(.system(size: 12))
                        .foregroundStyle(BridgeTheme.textMuted)
                }

                BridgeCard {
                    Text("Bảo vệ Kho Git")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    Toggle(isOn: Binding(
                        get: { cfg.bridge_docs_auto_gitignore },
                        set: { val in
                            store.dispatchCommand(
                                busyKey: "set_auto_gi",
                                action: "update_app_setting",
                                payload: ["key": .string("bridge_docs_auto_gitignore"), "value": .string(val ? "true" : "false")]
                            )
                        }
                    )) {
                        Text("Tự động thêm .bridge/ vào .gitignore")
                            .font(.system(size: 13.5))
                    }
                    .tint(BridgeTheme.emerald)

                    Text("✓ \(cfg.gitignore_status_label.isEmpty ? "Đã kiểm tra .gitignore dự án" : cfg.gitignore_status_label)")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(BridgeTheme.emerald)

                    BusyActionButton(
                        title: "+ Đảm bảo có trong .gitignore ngay",
                        style: .outline,
                        isBusy: store.isActionBusy("ens_gi"),
                        fullWidth: true
                    ) {
                        store.dispatchCommand(busyKey: "ens_gi", action: "ensure_bridge_gitignore")
                    }
                }

                BridgeCard {
                    Text("Chỉ mục Kế hoạch")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    Toggle(isOn: Binding(
                        get: { cfg.bridge_docs_enabled },
                        set: { val in
                            store.dispatchCommand(
                                busyKey: "set_br_en",
                                action: "update_app_setting",
                                payload: ["key": .string("bridge_docs_enabled"), "value": .string(val ? "true" : "false")]
                            )
                        }
                    )) {
                        Text("Tự động cập nhật INDEX.md cho Codex")
                            .font(.system(size: 13.5))
                    }
                    .tint(BridgeTheme.emerald)

                    BusyActionButton(
                        title: "↻ Đồng bộ lại INDEX.md",
                        busyTitle: "Đang đồng bộ...",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("sync_idx_05"),
                        fullWidth: true
                    ) {
                        store.dispatchCommand(busyKey: "sync_idx_05", action: "sync_bridge_docs")
                    }
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("5. Thành phẩm (.bridge)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            folderInput = cfg.bridge_docs_folder
        }
    }

    private func saveBridgeFolder() {
        let trimmed = folderInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        store.dispatchCommand(
            busyKey: "set_br_folder",
            action: "update_app_setting",
            payload: ["key": .string("bridge_docs_folder"), "value": .string(trimmed)],
            successToast: "Đã lưu thư mục thành phẩm '\(trimmed)'!"
        )
    }
}

// MARK: - 6/9 Không gian làm việc (`Bảng 8 - Trái`)

struct Settings06WorkspaceView: View {
    @ObservedObject var store: MobileSyncStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("DỰ ÁN ĐANG HOẠT ĐỘNG TRÊN PC")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(BridgeTheme.textMuted)

                    ForEach(store.state.projects) { proj in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(proj.is_selected ? "✓ \(proj.name)" : proj.name)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(proj.is_selected ? BridgeTheme.primaryBlue : BridgeTheme.textPrimary)
                                Spacer()
                                if !proj.is_selected {
                                    BusyActionButton(
                                        title: "Chuyển dự án",
                                        style: .outline,
                                        isBusy: store.isActionBusy("sw_\(proj.project_id)"),
                                        isEnabled: !store.state.workflows.action_busy
                                    ) {
                                        store.dispatchCommand(
                                            busyKey: "sw_\(proj.project_id)",
                                            action: "select_project",
                                            payload: ["project_id": .string(proj.project_id)]
                                        )
                                    }
                                } else {
                                    StatusPill(text: proj.status, tone: "blue", showDot: false)
                                }
                            }
                            Text(proj.workspace_path)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(BridgeTheme.textSecondary)
                        }
                        .padding(11)
                        .background(proj.is_selected ? BridgeTheme.primaryBlueSoft : BridgeTheme.bgShell)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(proj.is_selected ? BridgeTheme.primaryBlue : BridgeTheme.borderSubtle, lineWidth: 1)
                        )
                    }
                }

                BridgeCard {
                    Text("CƠ SỞ DỮ LIỆU TRẠNG THÁI")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(BridgeTheme.textMuted)
                    Text("bridge-v2.sqlite")
                        .font(.system(size: 14, weight: .bold))
                    Text("Chế độ kết nối WAL bền vững · Schema v9")
                        .font(.system(size: 12.5))
                        .foregroundStyle(BridgeTheme.textSecondary)
                    if !store.state.settings.state_db_path.isEmpty {
                        Text(store.state.settings.state_db_path)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                }

                BridgeCard {
                    Text("KHÓA BIÊN THƯ MỤC")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(BridgeTheme.textMuted)
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(BridgeTheme.emerald)
                        Text("Chặn mọi thao tác đọc/ghi vượt ra ngoài thư mục dự án (GOV-G04)")
                            .font(.system(size: 12.8, weight: .semibold))
                            .foregroundStyle(BridgeTheme.emerald)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(BridgeTheme.emeraldSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .navigationTitle("6. Không gian làm việc")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 7/9 Thực thi & Ngân sách (`5 / 5 / 3 / 3 / 2` — `Bảng 8 - Phải`)

struct Settings07ExecutionView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var limitInputs: [String: String] = [:]

    var body: some View {
        let canReset = store.state.budgets.first?.can_reset_used ?? !store.state.workflows.action_busy

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("NGÂN SÁCH AN TOÀN TÁC VỤ (5 / 5 / 3 / 3 / 2)")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(BridgeTheme.textMuted)

                    ForEach(store.state.budgets) { b in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("\(localizedBudgetTitle(b.key)): \(b.used) / \(b.limit)")
                                    .font(.system(size: 13.2, weight: .semibold))
                                    .foregroundStyle(BridgeTheme.textPrimary)
                                Spacer()
                                TextField("\(b.default_limit)", text: Binding(
                                    get: { limitInputs[b.key] ?? String(b.limit) },
                                    set: { limitInputs[b.key] = $0 }
                                ))
                                .keyboardType(.numberPad)
                                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                .multilineTextAlignment(.center)
                                .frame(width: 54)
                                .padding(.vertical, 6)
                                .background(BridgeTheme.bgSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .onSubmit {
                                    commitBudget(b.key)
                                }

                                Button(store.isActionBusy("bcap_\(b.key)") ? "..." : "Lưu") {
                                    commitBudget(b.key)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(store.isActionBusy("bcap_\(b.key)"))
                            }

                            GeometryReader { geo in
                                let ratio = b.limit > 0 ? min(1.0, CGFloat(b.used) / CGFloat(b.limit)) : 0
                                ZStack(alignment: .leading) {
                                    Capsule().fill(BridgeTheme.bgSubtle).frame(height: 6)
                                    Capsule()
                                        .fill(b.used >= b.limit ? BridgeTheme.dangerRed : BridgeTheme.primaryBlue)
                                        .frame(width: geo.size.width * ratio, height: 6)
                                }
                            }
                            .frame(height: 6)
                        }
                        Divider()
                    }

                    BusyActionButton(
                        title: "↺ Đặt lại bộ đếm đã dùng về 0",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("rst_budgets_used"),
                        isEnabled: canReset,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "rst_budgets_used",
                            action: "reset_budgets_used",
                            successToast: "Đã đặt lại toàn bộ bộ đếm ngân sách đã dùng về 0!"
                        )
                    }

                    BusyActionButton(
                        title: "Khôi phục trần 5 / 5 / 3 / 3 / 2",
                        style: .outline,
                        isBusy: store.isActionBusy("rst_budget_caps"),
                        fullWidth: true
                    ) {
                        limitInputs.removeAll()
                        store.dispatchCommand(
                            busyKey: "rst_budget_caps",
                            action: "restore_default_budget_limits",
                            successToast: "Đã khôi phục trần mặc định 5 / 5 / 3 / 3 / 2!"
                        )
                    }
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("7. Thực thi & Ngân sách")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Xong") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .font(.system(size: 14, weight: .semibold))
            }
        }
    }

    private func commitBudget(_ key: String) {
        let raw = limitInputs[key] ?? ""
        let parsed = max(1, min(50, Int(raw.trimmingCharacters(in: .whitespaces)) ?? 5))
        limitInputs[key] = String(parsed)
        store.dispatchCommand(
            busyKey: "bcap_\(key)",
            action: "commit_budget_limit",
            payload: [
                "budget_key": .string(key),
                "value": .string(String(parsed))
            ],
            successToast: "Đã cập nhật trần ngân sách \(localizedBudgetTitle(key)) = \(parsed)"
        )
    }

    private func localizedBudgetTitle(_ key: String) -> String {
        switch key {
        case "planning_revision": return "Sửa đổi kế hoạch"
        case "implementation_revision": return "Vòng sửa đổi thực thi"
        case "dynamic_replanning": return "Lập lại kế hoạch động"
        case "transport_retry": return "Thử lại kết nối phiên"
        case "reassessment": return "Tái đánh giá (Reassessment)"
        default: return key
        }
    }
}

// MARK: - 8/9 Bảo mật & VCP (`Bảng 9 - Trái`)

struct Settings08SecurityView: View {
    @ObservedObject var store: MobileSyncStore

    var body: some View {
        let cfg = store.state.settings

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("Mô hình Phân quyền DA0 – DA4")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    authorityRow("DA3 (Người dùng):", "Quyền tối cao sản phẩm & phạm vi", tone: BridgeTheme.primaryBlue)
                    Divider()
                    authorityRow("DA2 (Codex):", "Duyệt kỹ thuật & quyền phạm vi hẹp", tone: BridgeTheme.textSecondary)
                    Divider()
                    authorityRow("DA0 (Bridge):", "Kiểm soát 7 cổng HG-01..07 & VCP", tone: BridgeTheme.textSecondary)
                }

                BridgeCard {
                    HStack {
                        Text("Quy tắc Bất biến")
                            .font(.system(size: 14, weight: .bold))
                        Spacer()
                        StatusPill(text: "Đang bật", tone: "green")
                    }

                    lockedRuleRow("Tách biệt Thực thi ≠ Kiểm chứng (SoD)")
                    Divider()
                    lockedRuleRow("Kiểm chứng Độc lập Mù (Blind-First)")
                    Divider()
                    lockedRuleRow("Cấm cấp quyền vô thời hạn (Chỉ 1 lần / Theo bước / Theo tác vụ)")
                    Divider()
                    lockedRuleRow("Quy tắc VCP: Cấm cả 5 AI tự chạy lệnh git commit")
                }

                BridgeCard {
                    Toggle(isOn: Binding(
                        get: { cfg.vcp_local_commit_enabled },
                        set: { val in
                            store.dispatchCommand(
                                busyKey: "set_vcp_en",
                                action: "update_app_setting",
                                payload: ["key": .string("vcp_local_commit_enabled"), "value": .string(val ? "true" : "false")]
                            )
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cho phép Bridge DA0 chạy VCP Local Commit")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text("Đối chiếu SHA-256 tệp mục tiêu sau khi Nghiệm thu; không bao giờ chạy git push.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                    }
                    .tint(BridgeTheme.emerald)
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .navigationTitle("8. Bảo mật & VCP")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func authorityRow(_ left: String, _ right: String, tone: Color) -> some View {
        HStack(alignment: .top) {
            Text(left)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(BridgeTheme.textPrimary)
            Spacer()
            Text(right)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(tone)
                .multilineTextAlignment(.trailing)
        }
    }

    private func lockedRuleRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 12))
                .foregroundStyle(BridgeTheme.textSecondary)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(BridgeTheme.textPrimary)
        }
    }
}

// MARK: - 9/9 Nâng cao & Khóa cứng (`Bảng 9 - Phải`)

struct Settings09AdvancedView: View {
    @ObservedObject var store: MobileSyncStore
    @State private var journalRowsInput: String = "2000"

    var body: some View {
        let cfg = store.state.settings

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BridgeCard {
                    Text("Nhật ký & Bảo trì")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Giới hạn lưu nhật ký slot_journal:")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Phạm vi: 200–20.000 dòng (Prune O(1))")
                                .font(.system(size: 11.5))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                        Spacer()
                        TextField("2000", text: $journalRowsInput)
                            .keyboardType(.numberPad)
                            .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                            .multilineTextAlignment(.trailing)
                            .frame(width: 82)
                            .padding(8)
                            .background(BridgeTheme.bgSubtle)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .onSubmit {
                                saveJournalRows()
                            }
                    }

                    BusyActionButton(
                        title: "Lưu giới hạn nhật ký",
                        style: .outline,
                        isBusy: store.isActionBusy("save_j_rows"),
                        fullWidth: true
                    ) {
                        saveJournalRows()
                    }

                    BusyActionButton(
                        title: "🧹 Dọn tác vụ đã hoàn tất / hủy",
                        busyTitle: "Đang dọn dẹp...",
                        style: .primaryBlue,
                        isBusy: store.isActionBusy("clean_tasks"),
                        isEnabled: !store.state.workflows.action_busy,
                        fullWidth: true
                    ) {
                        store.dispatchCommand(
                            busyKey: "clean_tasks",
                            action: "cleanup_finished_tasks",
                            payload: ["include_drafts": .bool(false)]
                        )
                    }
                }

                BridgeCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("5 Nhóm Hằng số An toàn")
                                .font(.system(size: 14, weight: .bold))
                            Text("Khóa cứng bắt buộc (Không cho phép sửa)")
                                .font(.system(size: 12))
                                .foregroundStyle(BridgeTheme.textMuted)
                        }
                        Spacer()
                        Image(systemName: "lock.fill")
                            .foregroundStyle(BridgeTheme.dangerRed)
                    }

                    hardLockedRow("Tách biệt Quyền SoD & Blind-First")
                    Divider()
                    hardLockedRow("Cấm quyền Always vô thời hạn")
                    Divider()
                    hardLockedRow("Khóa biên thư mục dự án (GOV-G04)")
                    Divider()
                    hardLockedRow("Khóa ghi đơn Single-Writer (GOV-G05)")
                    Divider()
                    hardLockedRow("Khóa bảo vệ tệp hệ thống DEC-144")
                }
            }
            .padding(14)
        }
        .background(BridgeTheme.bgShell)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("9. Nâng cao & Khóa cứng")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Xong") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .font(.system(size: 14, weight: .semibold))
            }
        }
        .onAppear {
            journalRowsInput = String(cfg.max_retained_journal_rows)
        }
    }

    private func saveJournalRows() {
        let val = max(200, min(20000, Int(journalRowsInput.trimmingCharacters(in: .whitespaces)) ?? 2000))
        journalRowsInput = String(val)
        store.dispatchCommand(
            busyKey: "save_j_rows",
            action: "commit_tunable_constant",
            payload: [
                "key": .string("max_retained_journal_rows"),
                "value": .string(String(val))
            ],
            successToast: "Đã lưu giới hạn slot_journal = \(val) dòng!"
        )
    }

    private func hardLockedRow(_ label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 12))
                .foregroundStyle(BridgeTheme.dangerRed)
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(BridgeTheme.textPrimary)
        }
    }
}
