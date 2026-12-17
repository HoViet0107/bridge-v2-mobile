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
    @ObservedObject private var notifCenter: NotificationCenterStore

    init(store: MobileSyncStore) {
        self.store = store
        self._notifCenter = ObservedObject(wrappedValue: store.notificationCenter)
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

            // NOTIF-05A / 05B: In-App Notification Banner Overlay (Strictly separate from Action Toast)
            if let banner = notifCenter.activeBanner {
                InAppNotificationBannerOverlay(
                    banner: banner,
                    onTap: {
                        store.openNotificationBanner(banner)
                    },
                    onDismiss: {
                        notifCenter.dismissActiveBanner()
                    }
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // NOTIF-06: Transient Bottom Action Feedback Toast
            if let toast = store.toastMessage {
                VStack {
                    Spacer()
                    ActionToastOverlay(
                        message: toast,
                        tone: store.toastTone,
                        onTap: {
                            store.openToastTarget()
                        },
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.15)) {
                                store.toastMessage = nil
                            }
                        }
                    )
                }
                .allowsHitTesting(true)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $store.showPairingSheet) {
            PairingScannerView(store: store)
        }
        .sheet(isPresented: $store.showProjectSelectorSheet) {
            ProjectSelectorSheetView(store: store)
        }
        .sheet(isPresented: $store.showNotificationCenterSheet) {
            NotificationsCenterView(store: store)
        }
    }
}
