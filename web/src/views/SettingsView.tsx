import React, { useState } from 'react';
import {
  Bell,
  ChevronLeft,
  ChevronRight,
  Copy,
  Cpu,
  Database,
  FileCode2,
  FolderGit2,
  Gauge,
  GitBranch,
  Lock,
  Monitor,
  QrCode,
  RefreshCw,
  ShieldCheck,
  SlidersHorizontal,
  Sparkles,
  Trash2,
  Wifi,
  Wrench,
} from 'lucide-react';
import { displayEndpoint, useBridgeStore } from '../core/syncStore';
import { connectionPalette } from '../core/theme';
import { isCloudflareEndpoint } from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import { BridgeCard, BusyButton, SlotIcon, StatusPill } from '../components/UiAtoms';

const CoordinatorAgentCard: React.FC = () => {
  const store = useBridgeStore();
  const isCarbonCoord = (store.state.settings.coordinator_agent ?? 'codex').toLowerCase() === 'carbon';
  const switchCoordinator = (agent: 'codex' | 'carbon') => {
    void store.dispatchCommand(
      `set_coord_${agent}`,
      'update_app_setting',
      { key: 'coordinator_agent', value: agent },
    );
  };
  return (
    <BridgeCard>
      <div className="flex items-start justify-between gap-2">
        <div className="min-w-0">
          <div className="flex items-center gap-1.5 text-[13.5px] font-bold text-[#0F172A]">
            <Sparkles className="w-4 h-4 text-[#2563EB] shrink-0" />
            <span>Đặc vụ Điều phối chính</span>
          </div>
          <div className="text-[11.5px] text-[#64748B] leading-snug mt-0.5">
            Tự động điều hướng Kênh Chung, Lập kế hoạch, Điều chỉnh kế hoạch &amp; Thẩm định quyền (bàn giao đủ ngữ cảnh 2 chiều).
          </div>
        </div>
        <StatusPill
          text={isCarbonCoord ? '04 · Carbon' : '01 · Codex'}
          tone={isCarbonCoord ? 'blue' : 'green'}
        />
      </div>
      <div className="grid grid-cols-2 gap-2">
        {[
          { key: 'codex' as const, label: '01 · Codex', sub: 'Mặc định (OpenAI)', active: !isCarbonCoord },
          { key: 'carbon' as const, label: '04 · Carbon', sub: 'AGY · Chỉ đọc', active: isCarbonCoord },
        ].map((opt) => (
          <button
            key={opt.key}
            type="button"
            disabled={!store.isConnectedToPc}
            onClick={() => switchCoordinator(opt.key)}
            className={`py-2 px-2.5 rounded-xl border text-left transition-colors ${
              opt.active
                ? 'bg-[#2563EB] text-white border-[#2563EB]'
                : 'bg-[#F8FAFC] text-[#0F172A] border-[#CBD5E1]'
            } ${!store.isConnectedToPc ? 'opacity-60' : ''}`}
          >
            <div className="text-[12.5px] font-bold">{opt.label}</div>
            <div className={`text-[10.5px] ${opt.active ? 'text-[#DBEAFE]' : 'text-[#64748B]'}`}>{opt.sub}</div>
          </button>
        ))}
      </div>
      {store.state.settings.codex_quota_exhausted && !isCarbonCoord && (
        <div className="text-[11.5px] font-semibold text-[#92400E] bg-[#FFFBEB] border border-[#F59E0B] rounded-lg px-2.5 py-1.5">
          Codex hiện đã hết hạn mức (quota/token) — khuyên chuyển sang <b>04 · Carbon</b> để tiếp tục ngay.
        </div>
      )}
    </BridgeCard>
  );
};

type SettingsPageId =
  | 'general'
  | 'notifications'
  | 'connection'
  | 'agents'
  | 'workflows'
  | 'artifacts'
  | 'workspace'
  | 'budgets'
  | 'security'
  | 'advanced';

const PAGE_TITLES: Record<SettingsPageId, string> = {
  general: 'Tổng quan',
  notifications: 'Thông báo & Giờ yên tĩnh',
  connection: 'Kết nối & Đồng bộ',
  agents: 'Đặc vụ (6 Slot + 2 Orch)',
  workflows: 'Quy trình',
  artifacts: 'Thành phẩm (.bridge)',
  workspace: 'Không gian làm việc',
  budgets: 'Thực thi & Ngân sách',
  security: 'Bảo mật & VCP',
  advanced: 'Nâng cao & Khóa cứng',
};

export const SettingsView: React.FC = () => {
  const store = useBridgeStore();
  const conn = connectionPalette(store.connectionBadge);
  const ep = store.endpoint;
  const isCf = isCloudflareEndpoint(ep);
  const page = store.selectedSettingsPage as SettingsPageId | null;

  if (page && PAGE_TITLES[page]) {
    return (
      <div className="flex flex-col h-full bg-[#F7F8FA]">
        <div className="sticky top-0 z-20 bg-white border-b border-[#E2E8F0] safe-pt">
          <div className="h-[52px] px-2 flex items-center gap-2">
            <button
              type="button"
              onClick={() => store.setSelectedSettingsPage(null)}
              className="inline-flex items-center gap-0.5 px-1.5 h-10 text-[#2563EB] font-semibold text-[14.5px] shrink-0"
            >
              <ChevronLeft className="w-5 h-5" />
              Cài đặt
            </button>
            <span className="text-[15.5px] font-bold text-[#0F172A] truncate flex-1">
              {PAGE_TITLES[page]}
            </span>
          </div>
        </div>
        <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3.5 min-w-0">
          <SettingsSubPage page={page} />
        </div>
      </div>
    );
  }

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3.5 min-w-0">
        <div>
          <h1 className="text-[22px] font-bold text-[#0F172A]">Cài đặt</h1>
          <p className="text-[12.5px] text-[#475569]">Đồng bộ 1:1 với Bridge V2 PC · PWA không cần SideStore</p>
        </div>

        {/* Compact Live Connection Card */}
        <button
          type="button"
          onClick={() => store.setSelectedSettingsPage('connection')}
          className="tap-scale shrink-0 w-full text-left"
        >
          <BridgeCard border={conn.border}>
            <div className="flex items-center gap-3">
              <div
                className="w-11 h-11 rounded-full flex items-center justify-center shrink-0"
                style={{ backgroundColor: conn.bg }}
              >
                {ep ? (
                  <Monitor className="w-5 h-5" style={{ color: conn.fg }} />
                ) : (
                  <QrCode className="w-5 h-5" style={{ color: conn.fg }} />
                )}
              </div>
              <div className="min-w-0 flex-1">
                <div className="text-[14.5px] font-bold text-[#0F172A] truncate">
                  PC: {ep?.pcName || store.state.pc_name}
                </div>
                <div className="flex items-center gap-1.5 text-[12px] font-semibold" style={{ color: conn.fg }}>
                  <span className="w-2 h-2 rounded-full" style={{ backgroundColor: conn.dot }} />
                  {conn.label}
                </div>
                {ep && (
                  <div className="text-[11px] font-mono text-[#64748B] truncate mt-0.5">
                    {isCf ? 'Cloudflare HTTPS' : 'Tailscale'}: {displayEndpoint(ep)}
                  </div>
                )}
              </div>
              <ChevronRight className="w-4 h-4 text-[#94A3B8] shrink-0" />
            </div>
          </BridgeCard>
        </button>

        {/* Primary Coordinator Quick Selector */}
        <CoordinatorAgentCard />

        {/* Group 1 */}
        <SettingsGroup title="Kết nối &amp; Tùy chỉnh chung">
          <SettingsNavRow
            icon={<SlidersHorizontal className="w-4 h-4 text-[#2563EB]" />}
            iconBg="#EFF6FF"
            title="1. Tổng quan"
            subtitle="Giao diện sáng, ngôn ngữ, thời lượng thông báo"
            onClick={() => store.setSelectedSettingsPage('general')}
          />
          <SettingsNavRow
            icon={<Bell className="w-4 h-4 text-[#D97706]" />}
            iconBg="#FEF3C7"
            title="Thông báo &amp; Giờ yên tĩnh"
            subtitle={store.notifPrefs.quietHoursEnabled ? 'Đang bật giờ yên tĩnh 23:00–07:00' : 'Cảnh báo nổi trong ứng dụng'}
            onClick={() => store.setSelectedSettingsPage('notifications')}
          />
          <SettingsNavRow
            icon={<Wifi className="w-4 h-4 text-[#0F766E]" />}
            iconBg="#CCFBF1"
            title="2. Kết nối &amp; Đồng bộ"
            subtitle={ep ? `${isCf ? 'Cloudflare BTUN1' : 'Tailscale'} · ntfy` : 'Chưa ghép nối PC'}
            onClick={() => store.setSelectedSettingsPage('connection')}
          />
        </SettingsGroup>

        {/* Group 2 */}
        <SettingsGroup title="Đặc vụ, Quy trình &amp; Thành phẩm">
          <SettingsNavRow
            icon={<Cpu className="w-4 h-4 text-[#2563EB]" />}
            iconBg="#DBEAFE"
            title="3. Đặc vụ (6 Slot)"
            subtitle="Vai trò từng slot &amp; định tuyến CX1–CX4"
            onClick={() => store.setSelectedSettingsPage('agents')}
          />
          <SettingsNavRow
            icon={<GitBranch className="w-4 h-4 text-[#7C3AED]" />}
            iconBg="#EDE9FE"
            title="4. Quy trình"
            subtitle={`Chế độ mặc định: ${store.state.workflows.execution_mode_label || 'Chạy Từng Bước'}`}
            onClick={() => store.setSelectedSettingsPage('workflows')}
          />
          <SettingsNavRow
            icon={<FileCode2 className="w-4 h-4 text-[#16A34A]" />}
            iconBg="#DCFCE7"
            title="5. Thành phẩm (.bridge)"
            subtitle={store.state.settings.gitignore_status_label || 'Quản lý thư mục .bridge & .gitignore'}
            onClick={() => store.setSelectedSettingsPage('artifacts')}
          />
        </SettingsGroup>

        {/* Group 3 */}
        <SettingsGroup title="An toàn, Ngân sách &amp; Hệ thống">
          <SettingsNavRow
            icon={<FolderGit2 className="w-4 h-4 text-[#475569]" />}
            iconBg="#F1F5F9"
            title="6. Không gian làm việc"
            subtitle={store.state.active_project_name || 'Chưa chọn dự án'}
            onClick={() => store.setSelectedSettingsPage('workspace')}
          />
          <SettingsNavRow
            icon={<Gauge className="w-4 h-4 text-[#D97706]" />}
            iconBg="#FEF3C7"
            title="7. Thực thi &amp; Ngân sách"
            subtitle="Trần vòng lặp an toàn 5 / 5 / 3 / 3 / 2"
            onClick={() => store.setSelectedSettingsPage('budgets')}
          />
          <SettingsNavRow
            icon={<ShieldCheck className="w-4 h-4 text-[#15803D]" />}
            iconBg="#DCFCE7"
            title="8. Bảo mật &amp; VCP"
            subtitle="Quy tắc DA0–DA4 &amp; commit cục bộ Luna"
            onClick={() => store.setSelectedSettingsPage('security')}
          />
          <SettingsNavRow
            icon={<Wrench className="w-4 h-4 text-[#475569]" />}
            iconBg="#E2E8F0"
            title="9. Nâng cao &amp; Khóa cứng"
            subtitle="Nhật ký SQLite, dọn tác vụ &amp; 5 khóa an toàn"
            onClick={() => store.setSelectedSettingsPage('advanced')}
          />
        </SettingsGroup>

        <div className="text-center text-[11px] text-[#94A3B8] pb-2">
          Bridge V2 Mobile Web PWA · Ghim ra Màn hình chính để dùng vĩnh viễn không hết hạn
        </div>
      </div>
    </div>
  );
};

const SettingsGroup: React.FC<{ title: string; children: React.ReactNode }> = ({ title, children }) => (
  <div className="shrink-0 flex flex-col gap-1.5">
    <div className="text-[12px] font-semibold text-[#64748B] px-1">{title}</div>
    <div className="bg-white rounded-[16px] border border-[#E2E8F0] divide-y divide-[#F1F5F9] overflow-hidden">
      {children}
    </div>
  </div>
);

const SettingsNavRow: React.FC<{
  icon: React.ReactNode;
  iconBg: string;
  title: string;
  subtitle?: string;
  onClick: () => void;
}> = ({ icon, iconBg, title, subtitle, onClick }) => (
  <button
    type="button"
    onClick={onClick}
    className="tap-scale w-full px-3.5 py-3 flex items-center gap-3 text-left active:bg-[#F8FAFC]"
  >
    <div
      className="w-8 h-8 rounded-lg flex items-center justify-center shrink-0"
      style={{ backgroundColor: iconBg }}
    >
      {icon}
    </div>
    <div className="min-w-0 flex-1">
      <div className="text-[13.5px] font-semibold text-[#0F172A] truncate">{title}</div>
      {subtitle && <div className="text-[11.5px] text-[#64748B] truncate mt-0.5">{subtitle}</div>}
    </div>
    <ChevronRight className="w-4 h-4 text-[#94A3B8] shrink-0" />
  </button>
);

const SettingsSubPage: React.FC<{ page: SettingsPageId }> = ({ page }) => {
  const store = useBridgeStore();
  const cfg = store.state.settings;
  const ep = store.endpoint;
  const isCf = isCloudflareEndpoint(ep);
  const [confirmUnpair, setConfirmUnpair] = useState(false);
  const topic = cfg.mobile_ntfy_topic || ep?.ntfyTopic || '';

  if (page === 'general') {
    return (
      <>
        <BridgeCard>
          <div className="flex items-center justify-between text-[13px]">
            <span className="font-semibold text-[#0F172A]">Giao diện</span>
            <StatusPill text="Light Theme chuẩn iOS" tone="blue" showDot={false} />
          </div>
          <div className="flex items-center justify-between text-[13px] pt-2 border-t border-[#F1F5F9]">
            <span className="font-semibold text-[#0F172A]">Ngôn ngữ hiển thị</span>
            <div className="flex gap-1.5">
              {(['vi', 'en'] as const).map((lang) => (
                <button
                  key={lang}
                  type="button"
                  onClick={() =>
                    void store.dispatchCommand('set_lang', 'update_app_setting', {
                      key: 'language',
                      value: lang,
                    })
                  }
                  className={`px-3 py-1 rounded-full text-[11.5px] font-bold border ${
                    cfg.language === lang
                      ? 'bg-[#2563EB] text-white border-[#2563EB]'
                      : 'bg-white text-[#475569] border-[#CBD5E1]'
                  }`}
                >
                  {lang === 'vi' ? 'Tiếng Việt' : 'English'}
                </button>
              ))}
            </div>
          </div>
        </BridgeCard>

        <BridgeCard>
          <ToggleRow
            label="Thông báo màn hình khóa"
            checked={cfg.notifications_enabled}
            onChange={(v) =>
              void store.dispatchCommand('set_not_en', 'update_app_setting', {
                key: 'notifications_enabled',
                value: v ? 'true' : 'false',
              })
            }
          />
          <ToggleRow
            label="Âm thanh cảnh báo"
            checked={cfg.sound_notifications_enabled}
            onChange={(v) =>
              void store.dispatchCommand('set_snd_en', 'update_app_setting', {
                key: 'sound_notifications_enabled',
                value: v ? 'true' : 'false',
              })
            }
          />
        </BridgeCard>

        <BridgeCard>
          <StepperRow
            label="Thời gian hiện toast (giây)"
            value={cfg.toast_duration_secs || 6}
            min={2}
            max={15}
            step={1}
            onChange={(v) =>
              void store.dispatchCommand('set_toast_s', 'commit_tunable_constant', {
                key: 'toast_duration_secs',
                value: v,
              })
            }
          />
          <StepperRow
            label="Thời gian nghỉ bộ dịch (giây)"
            value={cfg.translator_idle_timeout_secs || 180}
            min={30}
            max={600}
            step={30}
            onChange={(v) =>
              void store.dispatchCommand('set_tr_to', 'commit_tunable_constant', {
                key: 'translator_idle_timeout_secs',
                value: v,
              })
            }
          />
          <BusyButton
            title="Khôi phục mặc định"
            variant="outline"
            fullWidth
            isBusy={store.isActionBusy('rst_set')}
            onClick={() => void store.dispatchCommand('rst_set', 'reset_settings_default')}
          />
        </BridgeCard>
      </>
    );
  }

  if (page === 'notifications') {
    return (
      <>
        <BridgeCard>
          <ToggleRow
            label="Cảnh báo nổi trong ứng dụng (chỉ mục cần xử lý)"
            checked={store.notifPrefs.inAppBannersEnabled}
            onChange={(v) => store.updateNotifPrefs({ inAppBannersEnabled: v })}
          />
          <ToggleRow
            label="Giờ yên tĩnh (23:00 – 07:00)"
            checked={store.notifPrefs.quietHoursEnabled}
            onChange={(v) => store.updateNotifPrefs({ quietHoursEnabled: v })}
          />
          <BusyButton
            title="Khôi phục tùy chọn thông báo mặc định"
            variant="outline"
            fullWidth
            onClick={() => {
              store.resetNotifPrefs();
              store.showToast('Đã khôi phục tùy chọn thông báo mặc định.', 'green');
            }}
          />
        </BridgeCard>
        <BridgeCard bg="#EFF6FF" border="#BFDBFE">
          <div className="text-[12.5px] font-bold text-[#1E3A8A]">Nguyên tắc chống làm phiền</div>
          <div className="text-[12px] text-[#334155] leading-relaxed">
            Bridge V2 chỉ bật thông báo khẩn khi quy trình <b>bị chặn</b>, <b>cần cấp quyền</b>, <b>lỗi dừng</b> hoặc <b>chờ bạn nghiệm thu</b>.
          </div>
        </BridgeCard>
      </>
    );
  }

  if (page === 'connection') {
    return (
      <>
        <BridgeCard>
          <div className="text-[14px] font-bold text-[#0F172A] break-all [overflow-wrap:anywhere]">
            {ep ? `${isCf ? 'Cloudflare HTTPS' : 'Tailscale'}: ${displayEndpoint(ep)}` : 'Chưa ghép nối PC'}
          </div>
          <div className="grid grid-cols-2 gap-2">
            <BusyButton
              title={ep ? 'Ghép nối lại / Đổi PC' : 'Ghép nối PC'}
              icon={<QrCode className="w-4 h-4" />}
              variant="primary"
              onClick={() => store.setShowPairingSheet(true)}
            />
            <BusyButton
              title="Làm mới"
              icon={<RefreshCw className="w-4 h-4" />}
              variant="outline"
              onClick={() => void store.forceFullRefresh()}
            />
          </div>
          {ep && isCf && (
            <BusyButton
              title="Làm mới địa chỉ Tunnel (BTUN1)"
              icon={<Wifi className="w-4 h-4" />}
              variant="teal"
              fullWidth
              onClick={async () => {
                const updated = await store.refreshDiscovery(true);
                store.showToast(
                  updated
                    ? 'Đã tìm thấy link Cloudflare Tunnel mới và đang kết nối lại!'
                    : 'Đã kiểm tra Discovery — link hiện tại đang là mới nhất.',
                  updated ? 'green' : 'blue',
                );
                if (updated) await store.forceFullRefresh();
              }}
            />
          )}
          {ep &&
            (confirmUnpair ? (
              <div className="p-2.5 rounded-xl bg-[#FEF2F2] border border-[#FECACA] flex flex-col gap-2">
                <div className="text-[12px] text-[#991B1B] font-semibold">
                  Xác nhận thu hồi thiết bị Web PWA này khỏi PC?
                </div>
                <div className="grid grid-cols-2 gap-2">
                  <BusyButton title="Hủy" variant="outline" onClick={() => setConfirmUnpair(false)} />
                  <BusyButton
                    title="Thu hồi"
                    icon={<Trash2 className="w-4 h-4" />}
                    variant="danger"
                    onClick={() => {
                      setConfirmUnpair(false);
                      void store.revokeAndUnpair();
                    }}
                  />
                </div>
              </div>
            ) : (
              <BusyButton
                title="Thu hồi &amp; Ngắt ghép đôi"
                icon={<Trash2 className="w-4 h-4" />}
                variant="outline"
                fullWidth
                onClick={() => setConfirmUnpair(true)}
              />
            ))}
        </BridgeCard>

        <BridgeCard>
          <div className="flex items-center gap-2">
            <Bell className="w-4 h-4 text-[#2563EB]" />
            <div className="text-[14.5px] font-bold text-[#0F172A]">Thông báo đẩy màn hình khóa (ntfy)</div>
          </div>
          <div className="flex items-center gap-2 p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0]">
            <span className="text-[12px] font-mono text-[#0F172A] truncate flex-1">
              {topic || '(Chưa bật ntfy trên PC)'}
            </span>
            {topic && (
              <button
                type="button"
                onClick={() => store.copyText(topic, 'Đã chép Topic ntfy.', 'ntfy_topic')}
                className="inline-flex items-center gap-1 text-[12px] font-bold text-[#2563EB] shrink-0"
              >
                <Copy className="w-3.5 h-3.5" />
                {store.copiedKey === 'ntfy_topic' ? 'Đã chép' : 'Chép'}
              </button>
            )}
          </div>
          <ToggleRow
            label="Bật đẩy thông báo ntfy (< 0,5s)"
            checked={cfg.mobile_ntfy_enabled}
            onChange={(v) =>
              void store.dispatchCommand('set_ntfy_en', 'update_app_setting', {
                key: 'mobile_ntfy_enabled',
                value: v ? 'true' : 'false',
              })
            }
          />
          <BusyButton
            title="Gửi thông báo đẩy thử nghiệm"
            icon={<Bell className="w-4 h-4" />}
            variant="primary"
            isBusy={store.isActionBusy('test_push')}
            disabled={!store.endpoint}
            fullWidth
            onClick={() => void store.dispatchCommand('test_push', 'test_mobile_push')}
          />
        </BridgeCard>

        <BridgeCard bg="#EFF6FF" border="#BFDBFE">
          <div className="text-[13px] font-bold text-[#1E3A8A]">Cài đặt trên iPhone (Không cần SideStore)</div>
          <div className="text-[12px] text-[#334155] leading-relaxed">
            Trên Safari iPhone, bấm nút <b>Chia sẻ</b> → <b>Thêm vào Màn hình chính</b> để dùng toàn màn hình vĩnh viễn mà không bao giờ bị hết hạn 7 ngày.
          </div>
        </BridgeCard>
      </>
    );
  }

  if (page === 'agents') {
    return (
      <>
        <CoordinatorAgentCard />
        <BridgeCard>
          <div className="text-[14px] font-bold text-[#0F172A]">Kiến trúc 6 Slot + 2 Orchestrator</div>
          <div className="flex flex-col gap-2">
            {[
              { id: 'codex', name: '01 · Codex', role: 'Điều phối, khảo sát & lập kế hoạch (CX1–CX4)' },
              { id: 'hydrogen', name: '02 · Hydrogen', role: 'Khảo sát & tổng hợp ngữ cảnh' },
              { id: 'neon', name: '03 · Neon', role: 'Thực thi mã & sửa lỗi' },
              { id: 'carbon', name: '04 · Carbon', role: 'Kiểm chứng độc lập & bằng chứng' },
              { id: 'flexible', name: '05 · Linh hoạt', role: 'Phiên hỗ trợ linh hoạt' },
              { id: 'agent6', name: '06 · Helium', role: 'Phân tích nhẹ & khảo sát nhanh' },
              { id: 'neon_orchestrator', name: 'Neon Orchestrator', role: 'Phục hồi môi trường, build & chạy app' },
              { id: 'carbon_orchestrator', name: 'Carbon Orchestrator', role: 'Kiểm chứng GUI thật & thu bằng chứng' },
            ].map((item) => (
              <div key={item.id} className="flex items-center gap-2.5 p-2 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0]">
                <SlotIcon slotId={item.id} size="sm" />
                <div className="min-w-0">
                  <div className="text-[12.5px] font-bold text-[#0F172A]">{item.name}</div>
                  <div className="text-[11px] text-[#64748B]">{item.role}</div>
                </div>
              </div>
            ))}
          </div>
          <BusyButton
            title="Mở trang quản lý Đặc vụ"
            variant="primary"
            fullWidth
            onClick={() => {
              store.setSelectedSettingsPage(null);
              store.setSelectedTab(2);
            }}
          />
        </BridgeCard>
      </>
    );
  }

  if (page === 'workflows') {
    const curMode = store.state.workflows.execution_mode.toLowerCase();
    const isAuto = ['selected_task', 'bounded_auto', 'auto'].includes(curMode);
    return (
      <>
        <CoordinatorAgentCard />
        <BridgeCard>
          <div className="text-[13.5px] font-bold text-[#0F172A]">Chế độ thực thi mặc định</div>
          <div className="grid grid-cols-2 gap-2">
            {[
              { key: 'manual', label: 'Chạy Từng Bước', active: !isAuto },
              { key: 'selected_task', label: 'Chạy Tự Động', active: isAuto },
            ].map((m) => (
              <button
                key={m.key}
                type="button"
                onClick={() => void store.dispatchCommand('wf_mode', 'set_execution_mode', { mode: m.key })}
                className={`py-2.5 rounded-xl text-[12.5px] font-bold border ${
                  m.active
                    ? 'bg-[#2563EB] text-white border-[#2563EB]'
                    : 'bg-white text-[#0F172A] border-[#CBD5E1]'
                }`}
              >
                {m.label}
              </button>
            ))}
          </div>
        </BridgeCard>

        <BridgeCard>
          <StepperRow
            label="Giới hạn bàn giao bằng chứng (bytes)"
            value={cfg.evidence_handover_max_bytes || 3600}
            min={1000}
            max={20000}
            step={400}
            onChange={(v) =>
              void store.dispatchCommand('set_ev_max', 'commit_tunable_constant', {
                key: 'evidence_handover_max_bytes',
                value: v,
              })
            }
          />
          <StepperRow
            label="Ngưỡng thất bại trước khi đánh giá lại"
            value={cfg.reassessment_failure_threshold || 2}
            min={1}
            max={5}
            step={1}
            onChange={(v) =>
              void store.dispatchCommand('set_re_thr', 'commit_tunable_constant', {
                key: 'reassessment_failure_threshold',
                value: v,
              })
            }
          />
          {cfg.warning_text && (
            <div className="p-2.5 rounded-xl bg-[#FEF3C7] border border-[#FDE68A] text-[11.5px] text-[#92400E]">
              {cfg.warning_text}
            </div>
          )}
        </BridgeCard>
      </>
    );
  }

  if (page === 'artifacts') {
    return (
      <BridgeCard>
        <div className="flex items-center justify-between text-[13px]">
          <span className="font-semibold text-[#0F172A]">Thư mục tài liệu</span>
          <code className="font-mono text-[12px] text-[#2563EB] font-bold">{cfg.bridge_docs_folder || '.bridge'}</code>
        </div>
        <div className="flex flex-wrap items-center justify-between gap-2 text-[13px]">
          <span className="text-[#475569]">Trạng thái .gitignore:</span>
          <StatusPill text={cfg.gitignore_status_label || 'Chưa kiểm tra'} tone={cfg.gitignore_status_tone || 'gray'} showDot={false} />
        </div>
        <ToggleRow
          label="Tự động thêm .bridge/ vào .gitignore"
          checked={cfg.bridge_docs_auto_gitignore}
          onChange={(v) =>
            void store.dispatchCommand('tog_gi', 'toggle_bridge_docs_gitignore', { enabled: v })
          }
        />
        <BusyButton
          title="Kiểm tra & thêm .bridge/ vào .gitignore"
          variant="outline"
          fullWidth
          isBusy={store.isActionBusy('ensure_gi')}
          onClick={() => void store.dispatchCommand('ensure_gi', 'ensure_bridge_gitignore')}
        />
        <BusyButton
          title="Đồng bộ tài liệu .bridge/ ngay"
          variant="primary"
          fullWidth
          isBusy={store.isActionBusy('sync_docs')}
          onClick={() => void store.dispatchCommand('sync_docs', 'sync_bridge_docs')}
        />
      </BridgeCard>
    );
  }

  if (page === 'workspace') {
    return (
      <>
        <BridgeCard>
          <div className="flex items-center gap-2 text-[14px] font-bold text-[#0F172A]">
            <FolderGit2 className="w-4 h-4 text-[#2563EB]" />
            Dự án hiện tại: {store.state.active_project_name}
          </div>
          <div className="text-[11.5px] font-mono text-[#475569] bg-[#F8FAFC] p-2.5 rounded-xl border border-[#E2E8F0] break-all">
            {store.state.active_workspace_path || '(Chưa chọn workspace)'}
          </div>
          <BusyButton
            title="Chuyển / Quản lý dự án trên PC"
            variant="primary"
            fullWidth
            onClick={() => store.setShowProjectSheet(true)}
          />
        </BridgeCard>

        <BridgeCard>
          <div className="flex items-center gap-2 text-[13.5px] font-bold text-[#0F172A]">
            <Database className="w-4 h-4 text-[#0F766E]" />
            Cơ sở dữ liệu SQLite WAL
          </div>
          <div className="text-[11.5px] font-mono text-[#64748B] break-all">
            {cfg.state_db_path || 'bridge_v2_state.sqlite3 (mặc định trên PC)'}
          </div>
          <StatusPill text="GOV-G04 · Khóa biên Workspace" tone="green" className="self-start" />
        </BridgeCard>
      </>
    );
  }

  if (page === 'budgets') {
    return (
      <BridgeCard>
        <div className="text-[14px] font-bold text-[#0F172A]">Ngân sách vòng lặp an toàn</div>
        <div className="text-[12px] text-[#64748B]">
          Mặc định: 5 / 5 / 3 / 3 / 2. Chống lặp vô hạn và bảo vệ hạn mức AI.
        </div>
        {store.state.budgets.length === 0 ? (
          <div className="text-[12.5px] text-[#64748B] py-3">Chưa có dữ liệu ngân sách từ PC.</div>
        ) : (
          <div className="flex flex-col gap-3">
            {store.state.budgets.map((b) => {
              const pct = b.limit > 0 ? Math.min(100, Math.round((b.used / b.limit) * 100)) : 0;
              return (
                <div key={b.key} className="p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0] flex flex-col gap-1.5">
                  <div className="flex items-center justify-between gap-2 text-[12.5px]">
                    <span className="font-bold text-[#0F172A]">{b.label}</span>
                    <span className="font-mono font-bold text-[#0F172A]">
                      {b.used} / {b.limit}
                    </span>
                  </div>
                  <div className="h-1.5 rounded-full bg-[#E2E8F0] overflow-hidden">
                    <div
                      className="h-full rounded-full"
                      style={{
                        width: `${pct}%`,
                        backgroundColor: pct >= 90 ? '#DC2626' : pct >= 70 ? '#D97706' : '#2563EB',
                      }}
                    />
                  </div>
                  <div className="flex items-center justify-end gap-1.5">
                    <button
                      type="button"
                      onClick={() =>
                        void store.dispatchCommand(`bl_${b.key}`, 'commit_budget_limit', {
                          key: b.key,
                          limit: Math.max(1, b.limit - 1),
                        })
                      }
                      className="w-7 h-7 rounded-lg bg-white border border-[#CBD5E1] font-bold text-[#0F172A]"
                    >
                      −
                    </button>
                    <span className="text-[11px] text-[#64748B] px-1">Trần</span>
                    <button
                      type="button"
                      onClick={() =>
                        void store.dispatchCommand(`bl_${b.key}`, 'commit_budget_limit', {
                          key: b.key,
                          limit: Math.min(20, b.limit + 1),
                        })
                      }
                      className="w-7 h-7 rounded-lg bg-white border border-[#CBD5E1] font-bold text-[#0F172A]"
                    >
                      +
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        )}
        <BusyButton
          title="Đặt lại bộ đếm đã dùng về 0"
          variant="outline"
          fullWidth
          isBusy={store.isActionBusy('rst_b_used')}
          onClick={() => void store.dispatchCommand('rst_b_used', 'reset_budgets_used')}
        />
        <BusyButton
          title="Khôi phục trần 5 / 5 / 3 / 3 / 2"
          variant="primary"
          fullWidth
          isBusy={store.isActionBusy('rst_b_lim')}
          onClick={() => void store.dispatchCommand('rst_b_lim', 'restore_default_budget_limits')}
        />
      </BridgeCard>
    );
  }

  if (page === 'security') {
    return (
      <>
        <BridgeCard>
          <div className="text-[14px] font-bold text-[#0F172A]">Kiểm soát VCP &amp; Commit cục bộ</div>
          <ToggleRow
            label="Cho phép VCP Local Commit (Codex Luna – Low)"
            checked={cfg.vcp_local_commit_enabled}
            onChange={(v) =>
              void store.dispatchCommand('tog_vcp', 'toggle_vcp_local_commit', { enabled: v })
            }
          />
          <div className="text-[11.5px] text-[#64748B]">
            Không tự fallback model, không tự push/pull, không amend hoặc ghi đè lịch sử Git.
          </div>
        </BridgeCard>
        <BridgeCard>
          <div className="text-[13.5px] font-bold text-[#0F172A]">
            Quy tắc quản trị DA0–DA4 ({store.state.governance.rules.length})
          </div>
          {store.state.governance.rules.length === 0 ? (
            <div className="text-[12px] text-[#64748B]">Chưa tải danh sách quy tắc từ PC.</div>
          ) : (
            store.state.governance.rules.map((r) => (
              <div key={r.rule_id} className="p-2 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0] text-[12px]">
                <div className="flex items-center justify-between gap-2 font-bold text-[#0F172A]">
                  <span className="font-mono">{r.rule_id}</span>
                  <StatusPill text={r.tier} tone="blue" showDot={false} />
                </div>
                <div className="text-[#475569] mt-0.5">{r.summary}</div>
              </div>
            ))
          )}
        </BridgeCard>
      </>
    );
  }

  // advanced
  return (
    <>
      <BridgeCard>
        <StepperRow
          label="Số dòng nhật ký tối đa lưu giữ"
          value={cfg.max_retained_journal_rows || 2000}
          min={500}
          max={10000}
          step={500}
          onChange={(v) =>
            void store.dispatchCommand('set_jrn', 'commit_tunable_constant', {
              key: 'max_retained_journal_rows',
              value: v,
            })
          }
        />
        <BusyButton
          title="Dọn tác vụ đã hoàn tất / hủy"
          icon={<Trash2 className="w-4 h-4" />}
          variant="outline"
          fullWidth
          isBusy={store.isActionBusy('cln_tasks')}
          onClick={() => void store.dispatchCommand('cln_tasks', 'cleanup_finished_tasks')}
        />
      </BridgeCard>

      <BridgeCard>
        <div className="flex items-center gap-1.5 text-[14px] font-bold text-[#0F172A]">
          <Lock className="w-4 h-4 text-[#16A34A]" />
          5 Khóa cứng an toàn bất biến
        </div>
        {[
          'GOV-G04: Cách ly tuyệt đối biên Workspace dự án',
          'Single-Writer: Một thời điểm chỉ 1 agent ghi mã nguồn',
          'VCP: Không tự đánh dấu đạt khi thiếu bằng chứng thật',
          'No Auto-Push: Tuyệt đối không tự push, pull hay ghi đè Git',
          'Luna – Low: Chỉ dùng đúng model chỉ định khi commit cục bộ',
        ].map((txt) => (
          <div key={txt} className="text-[12px] text-[#334155] flex items-start gap-2">
            <ShieldCheck className="w-3.5 h-3.5 text-[#16A34A] shrink-0 mt-0.5" />
            <span>{txt}</span>
          </div>
        ))}
      </BridgeCard>
    </>
  );
};

const ToggleRow: React.FC<{ label: string; checked: boolean; onChange: (v: boolean) => void }> = ({
  label,
  checked,
  onChange,
}) => (
  <button
    type="button"
    onClick={() => onChange(!checked)}
    className="flex items-center justify-between gap-3 py-1.5 text-left"
  >
    <span className="text-[13px] text-[#0F172A]">{label}</span>
    <span
      className={`w-11 h-6 rounded-full p-0.5 transition-colors shrink-0 flex items-center ${
        checked ? 'bg-[#16A34A] justify-end' : 'bg-[#CBD5E1] justify-start'
      }`}
    >
      <span className="w-5 h-5 rounded-full bg-white shadow" />
    </span>
  </button>
);

const StepperRow: React.FC<{
  label: string;
  value: number;
  min: number;
  max: number;
  step: number;
  onChange: (next: number) => void;
}> = ({ label, value, min, max, step, onChange }) => (
  <div className="flex items-center justify-between gap-2 py-1">
    <span className="text-[12.5px] font-medium text-[#0F172A] flex-1">{label}</span>
    <div className="flex items-center gap-1.5 shrink-0">
      <button
        type="button"
        onClick={() => onChange(Math.max(min, value - step))}
        className="w-8 h-8 rounded-lg bg-[#F1F5F9] border border-[#CBD5E1] font-bold text-[#0F172A]"
      >
        −
      </button>
      <span className="min-w-[44px] text-center font-mono text-[12.5px] font-bold text-[#0F172A]">
        {value}
      </span>
      <button
        type="button"
        onClick={() => onChange(Math.min(max, value + step))}
        className="w-8 h-8 rounded-lg bg-[#F1F5F9] border border-[#CBD5E1] font-bold text-[#0F172A]"
      >
        +
      </button>
    </div>
  </div>
);
