import React, { useState } from 'react';
import { Bell, Copy, Monitor, QrCode, RefreshCw, ShieldAlert, Trash2, Wifi } from 'lucide-react';
import { displayEndpoint, useBridgeStore } from '../core/syncStore';
import { connectionPalette } from '../core/theme';
import { isCloudflareEndpoint } from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import { BridgeCard, BusyButton, StatusPill } from '../components/UiAtoms';

export const SettingsView: React.FC = () => {
  const store = useBridgeStore();
  const conn = connectionPalette(store.connectionBadge);
  const cfg = store.state.settings;
  const ep = store.endpoint;
  const isCf = isCloudflareEndpoint(ep);
  const [confirmUnpair, setConfirmUnpair] = useState(false);

  const topic = cfg.mobile_ntfy_topic || ep?.ntfyTopic || '';

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto scroll-ios p-3.5 flex flex-col gap-3.5">
        <div>
          <h1 className="text-[22px] font-bold text-[#0F172A]">Cài đặt</h1>
          <p className="text-[12.5px] text-[#475569]">Đồng bộ 1:1 với Bridge V2 PC · PWA không cần SideStore</p>
        </div>

        <BridgeCard border={conn.border}>
          <div className="flex items-center gap-3">
            <div className="w-11 h-11 rounded-full flex items-center justify-center shrink-0" style={{ backgroundColor: conn.bg }}>
              {ep ? <Monitor className="w-5 h-5" style={{ color: conn.fg }} /> : <QrCode className="w-5 h-5" style={{ color: conn.fg }} />}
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
          </div>

          <div className="grid grid-cols-2 gap-2">
            <BusyButton
              title={ep ? 'Đổi QR' : 'Quét QR'}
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
              title="Dò lại link Tunnel PC tự động (BTUN1)"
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

          {ep && (
            confirmUnpair ? (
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
                title="Thu hồi & Ngắt ghép đôi"
                icon={<Trash2 className="w-4 h-4" />}
                variant="outline"
                fullWidth
                onClick={() => setConfirmUnpair(true)}
              />
            )
          )}
        </BridgeCard>

        <BridgeCard>
          <div className="flex items-center gap-2">
            <Bell className="w-4 h-4 text-[#2563EB]" />
            <div className="text-[14.5px] font-bold text-[#0F172A]">Thông báo đẩy màn hình khóa (ntfy)</div>
          </div>
          <div className="text-[12px] text-[#475569]">
            Cài app <b>ntfy</b> từ App Store và đăng ký kênh bên dưới. Khi chạm vào thông báo, iPhone sẽ mở thẳng Web App Bridge V2.
          </div>
          <div className="flex items-center gap-2 p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0]">
            <span className="text-[12px] font-mono text-[#0F172A] truncate flex-1">
              {topic || '(Chưa bật ntfy trên PC)'}
            </span>
            {topic && (
              <button
                type="button"
                onClick={() => store.copyText(topic, 'Đã chép Topic ntfy.')}
                className="inline-flex items-center gap-1 text-[12px] font-bold text-[#2563EB] shrink-0"
              >
                <Copy className="w-3.5 h-3.5" />
                Chép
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
            title="Gửi thông báo đẩy thử nghiệm"
            icon={<Bell className="w-4 h-4" />}
            variant="primary"
            isBusy={store.isActionBusy('test_push')}
            disabled={!store.endpoint}
            fullWidth
            onClick={() => void store.dispatchCommand('test_push', 'test_mobile_push')}
          />
        </BridgeCard>

        <BridgeCard>
          <div className="text-[14.5px] font-bold text-[#0F172A]">Trạng thái CLI & Vận hành PC</div>
          <div className="grid grid-cols-2 gap-2 text-[12px]">
            <div className="p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0]">
              <div className="text-[#64748B]">Codex CLI</div>
              <div className="font-bold text-[#0F172A] truncate">{cfg.codex_cli_status}</div>
            </div>
            <div className="p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0]">
              <div className="text-[#64748B]">AGY CLI</div>
              <div className="font-bold text-[#0F172A] truncate">{cfg.agy_cli_status}</div>
            </div>
          </div>
          <div className="flex items-center justify-between text-[12.5px]">
            <span className="text-[#475569]">Trạng thái .gitignore:</span>
            <StatusPill text={cfg.gitignore_status_label || 'Chưa kiểm tra'} tone={cfg.gitignore_status_tone || 'gray'} showDot={false} />
          </div>
          <BusyButton
            title="Kiểm tra & thêm .bridge/ vào .gitignore"
            variant="outline"
            isBusy={store.isActionBusy('ensure_gi')}
            disabled={!store.isConnectedToPc}
            fullWidth
            onClick={() => void store.dispatchCommand('ensure_gi', 'ensure_bridge_gitignore')}
          />
        </BridgeCard>

        {store.state.budgets.length > 0 && (
          <BridgeCard>
            <div className="flex items-center justify-between gap-2">
              <div className="text-[14.5px] font-bold text-[#0F172A]">Ngân sách vòng lặp dùng chung</div>
              <ShieldAlert className="w-4 h-4 text-[#D97706]" />
            </div>
            {store.state.budgets.map((b) => (
              <div key={b.key} className="flex items-center justify-between text-[12.5px] py-1 border-b border-[#F1F5F9] last:border-0">
                <span className="text-[#334155]">{b.label}</span>
                <span className="font-mono font-bold text-[#0F172A]">
                  {b.used} / {b.limit}
                </span>
              </div>
            ))}
          </BridgeCard>
        )}

        <div className="text-center text-[11px] text-[#94A3B8] pb-2">
          Bridge V2 Mobile Web PWA · Ghim ra Màn hình chính để dùng vĩnh viễn không hết hạn
        </div>
      </div>
    </div>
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
