import React, { useState } from 'react';
import { Cpu, FileText, GitBranch, MessageSquare, Settings, Share, X } from 'lucide-react';
import { BridgeStoreProvider, useBridgeStore } from './core/syncStore';
import { InteractionView } from './views/InteractionView';
import { WorkflowsView } from './views/WorkflowsView';
import { AgentsView } from './views/AgentsView';
import { ArtifactsView } from './views/ArtifactsView';
import { SettingsView } from './views/SettingsView';
import { PairingModal } from './components/PairingModal';
import { ProjectSelectorSheet } from './components/ProjectSelectorSheet';
import { NotificationsCenterSheet } from './components/NotificationsCenterSheet';
import { NotifGlyph } from './components/UiAtoms';

const TABS = [
  { id: 0, label: 'Tương tác', icon: MessageSquare },
  { id: 1, label: 'Quy trình', icon: GitBranch },
  { id: 2, label: 'Đặc vụ', icon: Cpu },
  { id: 3, label: 'Thành phẩm', icon: FileText },
  { id: 4, label: 'Cài đặt', icon: Settings },
];

const A2HS_DISMISS_KEY = 'bridge_pwa_a2hs_dismissed_v1';

const AppShell: React.FC = () => {
  const store = useBridgeStore();
  const [isDesktop, setIsDesktop] = useState<boolean>(() =>
    typeof window !== 'undefined' ? window.innerWidth > 1024 : false,
  );
  React.useEffect(() => {
    const onResize = () => setIsDesktop(window.innerWidth > 1024);
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, []);
  const [showA2hsTip, setShowA2hsTip] = useState<boolean>(() => {
    try {
      const isIos = /iphone|ipad|ipod/i.test(navigator.userAgent);
      const isStandalone =
        window.matchMedia('(display-mode: standalone)').matches ||
        (window.navigator as unknown as { standalone?: boolean }).standalone === true;
      return isIos && !isStandalone && localStorage.getItem(A2HS_DISMISS_KEY) !== '1';
    } catch {
      return false;
    }
  });

  const hideTabBar =
    (store.selectedTab === 0 && Boolean(store.interactionOpenChannel)) ||
    (store.selectedTab === 1 && Boolean(store.viewedWorkflowId)) ||
    (store.selectedTab === 2 && Boolean(store.selectedAgentSlotId)) ||
    (store.selectedTab === 3 && Boolean(store.selectedArtifactId)) ||
    (store.selectedTab === 4 && Boolean(store.selectedSettingsPage));

  return (
    <div className="h-[100dvh] w-full flex flex-col lg:flex-row bg-[#F7F8FA] relative overflow-hidden">
      {/* Desktop/Laptop Persistent Left Sidebar (V4.0 responsive >= 1024px) */}
      {isDesktop && (
      <aside className="flex flex-col w-[216px] shrink-0 bg-white border-r border-[#E2E8F0]">
        <div className="h-[54px] px-4 flex items-center gap-2.5 border-b border-[#E2E8F0]">
          <div className="w-7 h-7 rounded-lg bg-[#2563EB] text-white font-bold text-[12px] flex items-center justify-center">
            B2
          </div>
          <div className="min-w-0">
            <div className="text-[13.5px] font-bold text-[#0F172A] leading-tight truncate">Bridge V2</div>
            <div className="text-[10px] text-[#64748B] truncate">V4.0 · GPT-6.2 Sol</div>
          </div>
        </div>
        <nav className="flex-1 p-2.5 space-y-1">
          {TABS.map((t) => {
            const Icon = t.icon;
            const active = store.selectedTab === t.id;
            return (
              <button
                key={t.id}
                type="button"
                onClick={() => store.setSelectedTab(t.id)}
                className={`w-full flex items-center gap-2.5 px-3 py-2.5 rounded-xl text-[13px] transition-colors ${
                  active
                    ? 'bg-[#EFF6FF] text-[#2563EB] font-bold border border-[#BFDBFE]'
                    : 'text-[#475569] hover:bg-[#F1F5F9] font-medium'
                }`}
              >
                <Icon className="w-4 h-4 shrink-0" strokeWidth={active ? 2.4 : 1.9} />
                <span className="truncate">{t.label}</span>
              </button>
            );
          })}
        </nav>
        <div className="p-3 border-t border-[#E2E8F0] text-[10.5px] text-[#64748B]">
          {store.endpoint ? 'Đã ghép nối PC host' : 'Chưa kết nối PC host'}
        </div>
      </aside>
      )}

      {/* Main Content Shell (full width on desktop, compact 600px friendly on phone) */}
      <div className="flex-1 min-w-0 h-full flex flex-col lg:max-w-none max-w-[600px] w-full mx-auto lg:mx-0 overflow-hidden shadow-sm lg:shadow-none">
      {/* Main Tab Body */}
      <main className="flex-1 min-h-0 min-w-0 w-full max-w-full overflow-x-hidden flex flex-col">
        {store.selectedTab === 0 && <InteractionView />}
        {store.selectedTab === 1 && <WorkflowsView />}
        {store.selectedTab === 2 && <AgentsView />}
        {store.selectedTab === 3 && <ArtifactsView />}
        {store.selectedTab === 4 && <SettingsView />}
      </main>

      {/* One-time iOS Safari Add-to-Home-Screen Helper */}
      {showA2hsTip && !hideTabBar && (
        <div className="mx-3 mb-2 p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] flex items-center gap-2 text-[11.5px] text-[#1E3A8A]">
          <Share className="w-4 h-4 text-[#2563EB] shrink-0" />
          <span className="flex-1">
            Mẹo iPhone: bấm <b>Chia sẻ → Thêm vào Màn hình chính</b> để dùng toàn màn hình vĩnh viễn không cần SideStore.
          </span>
          <button
            type="button"
            onClick={() => {
              setShowA2hsTip(false);
              try {
                localStorage.setItem(A2HS_DISMISS_KEY, '1');
              } catch {
                // ignore
              }
            }}
            className="text-[#475569] p-1"
          >
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* Uniform 5-Tab Bottom Bar (mobile/tablet only; desktop uses left sidebar) */}
      {!isDesktop && !hideTabBar && (
        <nav className="bg-white/95 backdrop-blur-md border-t border-[#E2E8F0] safe-pb shrink-0">
          <div className="grid grid-cols-5 h-[58px]">
            {TABS.map((t) => {
              const Icon = t.icon;
              const active = store.selectedTab === t.id;
              return (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => store.setSelectedTab(t.id)}
                  className={`tap-scale flex flex-col items-center justify-center gap-0.5 transition-colors ${
                    active ? 'text-[#2563EB]' : 'text-[#64748B]'
                  }`}
                >
                  <Icon className="w-5 h-5" strokeWidth={active ? 2.4 : 1.9} />
                  <span className={`text-[10px] leading-tight ${active ? 'font-bold' : 'font-medium'}`}>
                    {t.label}
                  </span>
                </button>
              );
            })}
          </div>
        </nav>
      )}

      {/* Top Overlay Stack: sits cleanly below the 52px sticky header so it never covers Quay lại / Dự án / Chuông */}
      {(store.activeBanner || store.toast) && (
        <div
          data-testid="app-top-overlay"
          className="fixed top-[calc(var(--safe-top)+56px)] inset-x-0 z-[70] px-3 flex flex-col items-center gap-2 pointer-events-none"
        >
          {store.activeBanner && (
            <div
              onClick={() => store.openBanner(store.activeBanner!)}
              className="pointer-events-auto w-full max-w-[540px] cursor-pointer bg-white rounded-2xl p-3 shadow-xl border flex items-start gap-2.5"
              style={{
                borderColor:
                  store.activeBanner.variant === 'criticalAlert'
                    ? '#FECACA'
                    : store.activeBanner.variant === 'decisionRequired'
                    ? '#FDE68A'
                    : '#BFDBFE',
              }}
            >
              <div className="w-8 h-8 rounded-full bg-[#F1F5F9] flex items-center justify-center shrink-0">
                <NotifGlyph title={store.activeBanner.title} tone={store.activeBanner.tone} size={18} />
              </div>
              <div className="min-w-0 flex-1">
                <div className="text-[13px] font-bold text-[#0F172A] truncate">{store.activeBanner.title}</div>
                {store.activeBanner.body && (
                  <div className="text-[11.5px] text-[#475569] line-clamp-2">{store.activeBanner.body}</div>
                )}
              </div>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  store.dismissBanner();
                }}
                className="text-[#64748B] p-1 shrink-0"
              >
                <X className="w-4 h-4" />
              </button>
            </div>
          )}

          {store.toast && (
            <div
              data-testid="app-top-toast"
              onClick={() => store.dismissToast()}
              className="pointer-events-auto w-full max-w-[540px] cursor-pointer rounded-xl px-3.5 py-2.5 shadow-lg text-[12.5px] font-semibold flex items-center justify-between gap-2 text-white"
              style={{
                backgroundColor:
                  store.toast.tone === 'green'
                    ? '#15803D'
                    : store.toast.tone === 'red'
                    ? '#DC2626'
                    : store.toast.tone === 'amber'
                    ? '#D97706'
                    : '#2563EB',
              }}
            >
              <span className="leading-snug">{store.toast.message}</span>
              <X className="w-4 h-4 shrink-0 opacity-85" />
            </div>
          )}
        </div>
      )}

      {/* Shared Modals / Sheets */}
      <PairingModal />
      <ProjectSelectorSheet />
      <NotificationsCenterSheet />
      </div>
    </div>
  );
};

export const App: React.FC = () => (
  <BridgeStoreProvider>
    <AppShell />
  </BridgeStoreProvider>
);

export default App;
