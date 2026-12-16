import SwiftUI
import UIKit

@main
struct BridgeMobileApp: App {
    @StateObject private var store = MobileSyncStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Configure crisp Light Theme iOS TabBar & NavigationBar appearance matching iPhone 13 design boards
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = UIColor.white
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
    }

    var body: some Scene {
        WindowGroup {
            RootTabShellView(store: store)
                .preferredColorScheme(.light)
                .onOpenURL { url in
                    store.handleIncomingURL(url)
                }
                .onChange(of: scenePhase) { newPhase in
                    switch newPhase {
                    case .active:
                        store.onSceneBecameActive()
                    case .background:
                        store.onSceneEnteredBackground()
                    default:
                        break
                    }
                }
        }
    }
}

struct RootTabShellView: View {
    @ObservedObject var store: MobileSyncStore

    private var pendingApprovalCount: Int {
        store.state.governance.approvals.filter {
            let st = $0.status.lowercased()
            return st == "pending" || st == "waiting for approval"
        }.count
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Exact Uniform 5-Tab Bottom Bar across ALL screens (`Tương tác · Quy trình · Đặc vụ · Thành phẩm · Cài đặt`)
            TabView(selection: $store.selectedTab) {
                InteractionView(store: store)
                    .tabItem {
                        Label("Tương tác", systemImage: "bubble.left.fill")
                    }
                    .tag(0)

                WorkflowsView(store: store)
                    .tabItem {
                        Label("Quy trình", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    .tag(1)

                AgentsView(store: store)
                    .tabItem {
                        Label("Đặc vụ", systemImage: "cpu")
                    }
                    .badge(pendingApprovalCount > 0 ? pendingApprovalCount : 0)
                    .tag(2)

                ArtifactsView(store: store)
                    .tabItem {
                        Label("Thành phẩm", systemImage: "doc.text")
                    }
                    .tag(3)

                SettingsView(store: store)
                    .tabItem {
                        Label("Cài đặt", systemImage: "gearshape.fill")
                    }
                    .tag(4)
            }
            .tint(BridgeTheme.primaryBlue)

            // Non-blocking Top Floating Toast Banner
            if let toast = store.toastMessage {
                let palette = BridgeTheme.toneColors(store.toastTone)
                HStack(spacing: 8) {
                    Circle()
                        .fill(palette.fg)
                        .frame(width: 8, height: 8)
                    Text(toast)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            store.toastMessage = nil
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(BridgeTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(palette.border, lineWidth: 1.2)
                )
                .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .contentShape(Rectangle())
                .onTapGesture {
                    store.openToastTarget()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $store.showPairingSheet) {
            PairingScannerView(store: store)
        }
    }
}
