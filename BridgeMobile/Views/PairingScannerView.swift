import AVFoundation
import SwiftUI

/// Screen 20B: Light Theme QR & Tailscale PIN Pairing Sheet (`BridgeMobile`)
struct PairingScannerView: View {
    @ObservedObject var store: MobileSyncStore
    @Environment(\.dismiss) private var dismiss

    @State private var manualHost: String = ""
    @State private var manualPort: String = "47821"
    @State private var manualPin: String = ""
    @State private var manualTunnelKey: String = ""
    @State private var manualMode: String = "tailscale"
    @State private var manualScheme: String = "http"
    @State private var parsedNonce: String = ""
    @State private var cameraAuthorized: Bool = false
    @State private var lastScannedRaw: String = ""

    var body: some View {
        let conn = BridgeTheme.connectionPalette(store.connectionBadge)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Light Theme Camera QR Viewfinder Frame
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(BridgeTheme.bgSubtle)
                                .frame(height: 235)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1.5)
                                )

                            if cameraAuthorized {
                                QRCodeCameraRepresentable { rawCode in
                                    handleScannedQR(rawCode)
                                }
                                .frame(height: 235)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(BridgeTheme.primaryBlue, lineWidth: 2)
                                        .padding(28)
                                )
                            } else {
                                VStack(spacing: 10) {
                                    Image(systemName: "qrcode.viewfinder")
                                        .font(.system(size: 40, weight: .light))
                                        .foregroundColor(BridgeTheme.primaryBlue)
                                    Text("Cấp quyền Camera để quét QR hoặc nhập IP Tailscale + mã PIN bên dưới.")
                                        .font(.system(size: 13))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 20)
                                }
                            }
                        }

                        Text("Mở Bridge V2 trên Windows PC → Cài đặt → Kết nối điện thoại để lấy mã QR hoặc mã PIN 6 số.")
                            .font(.system(size: 12))
                            .foregroundColor(BridgeTheme.textSecondary)
                    }

                    // Current Connection Status Card (Accurate ConnectionPalette)
                    if let ep = store.endpoint {
                        BridgeCard(background: conn.bg, border: conn.border) {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(conn.dot)
                                    .frame(width: 9, height: 9)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Đang ghép với: \(ep.pcName)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(BridgeTheme.textPrimary)
                                    Text("\(conn.label) · \(ep.displayEndpoint)")
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(conn.fg)
                                }
                                Spacer()
                            }
                        }
                    }

                    // Manual Tailscale Host + PIN Pairing Form (Light Theme)
                    BridgeCard(background: BridgeTheme.bgSurface) {
                        Text("Ghép nối bằng Cloudflare HTTPS / IP Tailscale & Mã PIN")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(BridgeTheme.textPrimary)

                        VStack(alignment: .leading, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Địa chỉ PC (URL Cloudflare, URI QR hoặc IP Tailscale)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(BridgeTheme.textSecondary)
                                TextField("https://xxxx.trycloudflare.com hoặc 100.80.12.34", text: $manualHost)
                                    .keyboardType(.URL)
                                    .textInputAutocapitalization(.never)
                                    .disableAutocorrection(true)
                                    .font(.system(size: 14, design: .monospaced))
                                    .padding(11)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.bgSubtle))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                            }

                            if manualHost.lowercased().contains("trycloudflare.com")
                                || manualHost.lowercased().hasPrefix("https://")
                                || !manualTunnelKey.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Khóa bảo mật Tunnel (X-Bridge-Tunnel-Key)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                    TextField("Tự điền khi quét QR hoặc dán URI ghép đôi", text: $manualTunnelKey)
                                        .textInputAutocapitalization(.never)
                                        .disableAutocorrection(true)
                                        .font(.system(size: 12.5, design: .monospaced))
                                        .padding(11)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.bgSubtle))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                                }
                            }

                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Cổng đồng bộ")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                    TextField("47821", text: $manualPort)
                                        .keyboardType(.numberPad)
                                        .font(.system(size: 14, design: .monospaced))
                                        .padding(11)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.bgSubtle))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                                }
                                .frame(width: 115)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Mã PIN 6 số")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(BridgeTheme.textSecondary)
                                    TextField("000000", text: $manualPin)
                                        .keyboardType(.numberPad)
                                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                                        .padding(11)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(BridgeTheme.bgSubtle))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(BridgeTheme.borderSubtle, lineWidth: 1))
                                }
                            }
                        }

                        BusyActionButton(
                            title: "Ghép nối với PC",
                            busyTitle: "Đang xác thực mã PIN...",
                            icon: "link.badge.plus",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("pair_pc"),
                            isEnabled: !manualHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                && (!manualPin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    || manualHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("bridgemobile://")),
                            fullWidth: true
                        ) {
                            Task {
                                let portNum = Int(manualPort.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 47821
                                await store.pairWithPC(
                                    host: manualHost.trimmingCharacters(in: .whitespacesAndNewlines),
                                    port: portNum,
                                    pin: manualPin.trimmingCharacters(in: .whitespacesAndNewlines),
                                    nonce: parsedNonce,
                                    scheme: manualScheme,
                                    mode: manualMode,
                                    tunnelKey: manualTunnelKey.trimmingCharacters(in: .whitespacesAndNewlines)
                                )
                            }
                        }
                    }

                    if let prov = store.provisioningStatus {
                        BridgeCard(background: BridgeTheme.bgSurface) {
                            HStack(spacing: 8) {
                                Image(systemName: "clock.badge.checkmark")
                                    .foregroundColor(prov.daysRemaining <= 1 ? BridgeTheme.dangerRed : BridgeTheme.amber)
                                Text(prov.warningBannerText ?? prov.statusSummaryText)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(BridgeTheme.textSecondary)
                            }
                        }
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgCanvas)
            .navigationTitle("Ghép nối Bridge PC (20B)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                if let ep = store.endpoint {
                    manualHost = ep.host
                    manualPort = "\(ep.port)"
                    manualMode = ep.mode
                    manualScheme = ep.scheme
                    manualTunnelKey = ep.tunnelKey
                }
                checkCameraPermission()
            }
        }
    }

    private func checkCameraPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraAuthorized = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    self.cameraAuthorized = granted
                }
            }
        default:
            cameraAuthorized = false
        }
    }

    private func handleScannedQR(_ raw: String) {
        guard let parsed = PairingQRPayload.parse(from: raw) else { return }
        guard raw != lastScannedRaw else { return }
        lastScannedRaw = raw
        Haptics.tapLight()
        manualPort = "\(parsed.port)"
        manualPin = parsed.pin
        parsedNonce = parsed.nonce
        manualMode = parsed.mode
        manualScheme = parsed.scheme
        manualTunnelKey = parsed.tunnelKey

        let isLoopbackQR = (parsed.host == "127.0.0.1" || parsed.host.lowercased() == "localhost")
        if !isLoopbackQR {
            manualHost = parsed.host
        } else if let ep = store.endpoint, !ep.host.isEmpty {
            manualHost = ep.host
        }

        let targetHost = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetHost.isEmpty else {
            store.showToast("Đã nhận mã PIN từ QR. Hãy nhập IP Tailscale hoặc URL Cloudflare rồi bấm Ghép nối.", tone: "blue")
            return
        }

        Task {
            await store.pairWithPC(
                host: targetHost,
                port: parsed.port,
                pin: parsed.pin,
                nonce: parsed.nonce,
                scheme: parsed.scheme,
                mode: parsed.mode,
                tunnelKey: parsed.tunnelKey
            )
        }
    }
}

struct QRCodeCameraRepresentable: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> QRCameraViewController {
        let vc = QRCameraViewController()
        vc.onCodeScanned = onScan
        return vc
    }

    func updateUIViewController(_ uiViewController: QRCameraViewController, context: Context) {}
}

final class QRCameraViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeScanned: ((String) -> Void)?
    private let captureSession = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        guard let videoDevice = AVCaptureDevice.default(for: .video),
              let videoInput = try? AVCaptureDeviceInput(device: videoDevice),
              captureSession.canAddInput(videoInput) else {
            return
        }
        captureSession.addInput(videoInput)

        let metadataOutput = AVCaptureMetadataOutput()
        if captureSession.canAddOutput(metadataOutput) {
            captureSession.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
            if metadataOutput.availableMetadataObjectTypes.contains(.qr) {
                metadataOutput.metadataObjectTypes = [.qr]
            }
        }

        let layer = AVCaptureVideoPreviewLayer(session: captureSession)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.layer.bounds
        view.layer.addSublayer(layer)
        self.previewLayer = layer

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.captureSession.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if captureSession.isRunning {
            DispatchQueue.global(qos: .background).async { [weak self] in
                self?.captureSession.stopRunning()
            }
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              obj.type == .qr,
              let value = obj.stringValue else {
            return
        }
        onCodeScanned?(value)
    }
}
