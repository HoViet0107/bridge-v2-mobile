import AVFoundation
import SwiftUI
import UIKit

struct PairingScannerView: View {
    @ObservedObject var store: MobileSyncStore
    @Environment(\.dismiss) private var dismiss

    @State private var hostInput: String = ""
    @State private var portInput: String = "47821"
    @State private var pinInput: String = ""
    @State private var scannedNonce: String = ""
    @State private var cameraAuthorized: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Camera QR Viewfinder (`Bảng 4 - Trái`)
                    BridgeCard(padding: 12) {
                        ZStack {
                            if cameraAuthorized {
                                QRCodeCameraRepresentable { rawCode in
                                    handleScannedQR(rawCode)
                                }
                                .frame(height: 230)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            } else {
                                VStack(spacing: 10) {
                                    Image(systemName: "qrcode.viewfinder")
                                        .font(.system(size: 46, weight: .light))
                                        .foregroundStyle(BridgeTheme.primaryBlue)
                                    Text("Mở Bridge V2 trên PC -> Cài đặt -> 2. Kết nối")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(BridgeTheme.textPrimary)
                                    Text("Hướng camera iPhone 13 vào mã QR trên màn hình PC hoặc nhập IP Tailscale + mã PIN 6 số bên dưới.")
                                        .font(.system(size: 12))
                                        .foregroundStyle(BridgeTheme.textSecondary)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 200)
                                .background(BridgeTheme.bgSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }

                            if !hostInput.isEmpty {
                                VStack {
                                    Text("\(hostInput):\(portInput)")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.black.opacity(0.68))
                                        .clipShape(Capsule())
                                        .padding(.top, 10)
                                    Spacer()
                                }
                            }
                        }
                    }

                    // 6-Digit PIN Display Pills + Manual Tailscale IP Fallback
                    BridgeCard {
                        Text("Xác thực Ghép đôi Tailscale WireGuard")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(BridgeTheme.textPrimary)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Địa chỉ IP Tailscale của máy tính PC (100.x.y.z)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(BridgeTheme.textSecondary)
                            HStack(spacing: 8) {
                                TextField("100.88.14.22", text: $hostInput)
                                    .keyboardType(.numbersAndPunctuation)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                                    .font(.system(size: 14, design: .monospaced))
                                    .padding(10)
                                    .background(BridgeTheme.bgSubtle)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                TextField("47821", text: $portInput)
                                    .keyboardType(.numberPad)
                                    .font(.system(size: 14, design: .monospaced))
                                    .frame(width: 82)
                                    .padding(10)
                                    .background(BridgeTheme.bgSubtle)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Mã PIN 6 chữ số hiển thị trên PC")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(BridgeTheme.textSecondary)
                            TextField("482-915", text: $pinInput)
                                .keyboardType(.numberPad)
                                .font(.system(size: 20, weight: .bold, design: .monospaced))
                                .multilineTextAlignment(.center)
                                .padding(11)
                                .background(BridgeTheme.bgSubtle)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(BridgeTheme.borderStrong, lineWidth: 1)
                                )
                        }

                        BusyActionButton(
                            title: "✓ Xác thực & Ghép đôi ngay",
                            busyTitle: "Đang xác thực Tailscale...",
                            style: .primaryBlue,
                            isBusy: store.isActionBusy("pair_pc"),
                            fullWidth: true
                        ) {
                            let port = Int(portInput.trimmingCharacters(in: .whitespaces)) ?? 47821
                            Task {
                                await store.pairWithPC(
                                    host: hostInput,
                                    port: port,
                                    pin: pinInput,
                                    nonce: scannedNonce
                                )
                            }
                        }
                    }

                    if let ep = store.endpoint {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Đã xác thực Tailscale WireGuard (\(ep.pcName))", systemImage: "checkmark.shield.fill")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(BridgeTheme.emerald)
                            Text("IP: \(ep.host):\(ep.port) · Đồng bộ tức thời seq #\(store.lastSeqId)")
                                .font(.system(size: 12))
                                .foregroundStyle(BridgeTheme.emerald)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BridgeTheme.emeraldSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(BridgeTheme.emeraldBorder, lineWidth: 1)
                        )
                    }
                }
                .padding(14)
            }
            .background(BridgeTheme.bgShell)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Ghép đôi Máy tính PC")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Xong") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
            }
            .onAppear {
                if let ep = store.endpoint {
                    hostInput = ep.host
                    portInput = String(ep.port)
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
        guard scannedNonce != parsed.nonce || pinInput != parsed.pin else { return }
        Haptics.notifySuccess()
        portInput = String(parsed.port)
        pinInput = parsed.pin
        scannedNonce = parsed.nonce

        let isLoopbackQR = (parsed.host == "127.0.0.1" || parsed.host.lowercased() == "localhost")
        if !isLoopbackQR {
            hostInput = parsed.host
        } else if hostInput == "127.0.0.1" || hostInput.lowercased() == "localhost" {
            hostInput = ""
        }

        let targetHost = hostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetHost.isEmpty else {
            Task { @MainActor in
                store.showToast("Đã nhận mã PIN từ QR. Hãy nhập IP Tailscale của máy tính (100.x.y.z) rồi bấm Ghép đôi.", tone: "blue")
            }
            return
        }
        Task {
            await store.pairWithPC(
                host: targetHost,
                port: parsed.port,
                pin: parsed.pin,
                nonce: parsed.nonce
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
