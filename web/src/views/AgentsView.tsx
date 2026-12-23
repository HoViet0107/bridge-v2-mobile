import React, { useMemo, useState } from 'react';
import {
  AlertTriangle,
  ChevronLeft,
  ChevronRight,
  Cpu,
  Plus,
  QrCode,
  RefreshCw,
  Search,
  Star,
} from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { slotIdentity } from '../core/theme';
import type { MobileSlotDto } from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import { BottomSheet, BridgeCard, BusyButton, EmptyStateCard, StatusPill } from '../components/UiAtoms';

export const AgentsView: React.FC = () => {
  const store = useBridgeStore();
  const [detailSlotId, setDetailSlotId] = useState<string | null>(store.selectedAgentSlotId);

  const slots = store.state.slots;
  const mainOrder = ['codex', 'hydrogen', 'neon', 'carbon', 'flexible'];
  const mainSlots = mainOrder
    .map((id) => slots.find((s) => s.slot_id.toLowerCase() === id))
    .filter((s): s is MobileSlotDto => Boolean(s));
  const agent6 = slots.find((s) => ['agent6', 'agent_6'].includes(s.slot_id.toLowerCase()));
  const orchestrators = slots.filter((s) => ['neon_orchestrator', 'carbon_orchestrator'].includes(s.slot_id.toLowerCase()));
  const primarySix = slots.filter((s) => !['neon_orchestrator', 'carbon_orchestrator'].includes(s.slot_id.toLowerCase()));
  const pendingApprovals = store.state.governance.approvals.filter((a) => a.status === 'pending');

  if (detailSlotId) {
    return <AgentDetailScreen slotId={detailSlotId} onBack={() => setDetailSlotId(null)} />;
  }

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto scroll-ios p-3.5 flex flex-col gap-3.5">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-[22px] font-bold text-[#0F172A]">Đặc vụ</h1>
            <p className="text-[12.5px] text-[#475569]">6 Slot chính, Orchestrator & Hạn mức AI</p>
          </div>
          <StatusPill text={`${primarySix.filter((s) => s.is_connected).length}/6 online`} tone="blue" />
        </div>

        {!store.endpoint ? (
          <EmptyStateCard
            icon={<QrCode className="w-8 h-8" />}
            title="Chưa kết nối Bridge PC"
            message="Ghép nối với Bridge V2 PC để quản lý kết nối, đổi phiên và xem hạn mức AI."
            actionLabel="Ghép nối ngay"
            onAction={() => store.setShowPairingSheet(true)}
          />
        ) : (
          <>
            {pendingApprovals.length > 0 && (
              <BridgeCard bg="#FEF3C7" border="#FDE68A">
                <div className="flex items-start gap-2.5">
                  <AlertTriangle className="w-5 h-5 text-[#D97706] shrink-0 mt-0.5" />
                  <div className="flex-1">
                    <div className="text-[13.5px] font-bold text-[#0F172A]">
                      {pendingApprovals.length} yêu cầu quyền đang chờ duyệt
                    </div>
                    {pendingApprovals.map((apr) => (
                      <div key={apr.approval_id} className="mt-2 p-2.5 rounded-xl bg-white border border-[#FDE68A] flex flex-col gap-2">
                        <div className="text-[12.5px] font-bold text-[#0F172A]">
                          {apr.slot_name} · {apr.action_kind}
                        </div>
                        <div className="text-[12px] text-[#475569]">{apr.rationale}</div>
                        <div className="grid grid-cols-2 gap-2">
                          <BusyButton
                            title="Phê duyệt"
                            variant="emerald"
                            isBusy={store.isActionBusy(`apr_${apr.approval_id}`)}
                            onClick={() =>
                              void store.dispatchCommand(`apr_${apr.approval_id}`, 'decide_approval', {
                                approval_id: apr.approval_id,
                                decision: 'approve',
                              })
                            }
                          />
                          <BusyButton
                            title="Từ chối"
                            variant="outline"
                            isBusy={store.isActionBusy(`rej_${apr.approval_id}`)}
                            onClick={() =>
                              void store.dispatchCommand(`rej_${apr.approval_id}`, 'decide_approval', {
                                approval_id: apr.approval_id,
                                decision: 'reject',
                              })
                            }
                          />
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              </BridgeCard>
            )}

            <div className="flex flex-col gap-2">
              <div className="text-[12.5px] font-semibold text-[#475569] px-0.5">5 Slot phối hợp chính</div>
              {mainSlots.map((slot) => (
                <SlotCard key={slot.slot_id} slot={slot} onClick={() => setDetailSlotId(slot.slot_id)} />
              ))}
            </div>

            {agent6 && (
              <div className="flex flex-col gap-2">
                <div className="text-[12.5px] font-semibold text-[#475569] px-0.5">Khảo sát & Phụ trợ (Helium)</div>
                <SlotCard slot={agent6} onClick={() => setDetailSlotId(agent6.slot_id)} />
              </div>
            )}

            {orchestrators.length > 0 && (
              <div className="flex flex-col gap-2">
                <div className="text-[12.5px] font-semibold text-[#475569] px-0.5">Orchestrator mở rộng</div>
                {orchestrators.map((slot) => (
                  <SlotCard key={slot.slot_id} slot={slot} onClick={() => setDetailSlotId(slot.slot_id)} />
                ))}
              </div>
            )}

            <BridgeCard>
              <div className="flex items-center justify-between gap-2">
                <div>
                  <div className="text-[15px] font-bold text-[#0F172A]">Hạn mức 2 gói AI</div>
                  <div className="text-[11.5px] text-[#475569]">Codex Pro & AGY Ultra</div>
                </div>
                <BusyButton
                  title="Làm mới"
                  icon={<RefreshCw className="w-3.5 h-3.5" />}
                  variant="outline"
                  isBusy={store.state.quotas.refreshing || store.isActionBusy('refresh_quotas')}
                  onClick={() => void store.dispatchCommand('refresh_quotas', 'refresh_quotas')}
                />
              </div>
              <QuotaBlock
                name="Codex Pro"
                pct5h={store.state.quotas.codex_5h_pct}
                pctWk={store.state.quotas.codex_wk_pct}
                summary={store.state.quotas.codex_summary}
                color="#2563EB"
              />
              <QuotaBlock
                name="AGY Ultra"
                pct5h={store.state.quotas.agy_5h_pct}
                pctWk={store.state.quotas.agy_wk_pct}
                summary={store.state.quotas.agy_summary}
                color="#7C3AED"
              />
            </BridgeCard>
          </>
        )}
      </div>
    </div>
  );
};

const SlotCard: React.FC<{ slot: MobileSlotDto; onClick: () => void }> = ({ slot, onClick }) => {
  const meta = slotIdentity(slot.slot_id, slot.display_name, slot.role_label);
  return (
    <button
      type="button"
      onClick={onClick}
      className="w-full text-left bg-white border border-[#E2E8F0] rounded-[14px] p-3 flex items-start gap-3 active:bg-[#F8FAFC]"
    >
      <div className="w-10 h-10 rounded-full flex items-center justify-center shrink-0" style={{ backgroundColor: meta.bg }}>
        <Cpu className="w-5 h-5" style={{ color: meta.fg }} />
      </div>
      <div className="min-w-0 flex-1">
        <div className="flex items-center justify-between gap-2">
          <span className="text-[14.5px] font-bold text-[#0F172A] truncate">
            {meta.shortName} · Slot {meta.slotNumber}
          </span>
          <StatusPill
            text={slot.is_connecting ? 'Đang nối...' : slot.is_connected ? 'Đã kết nối' : 'Ngắt'}
            tone={slot.is_connecting ? 'amber' : slot.is_connected ? 'green' : 'gray'}
          />
        </div>
        <div className="text-[12px] text-[#475569] truncate">
          {meta.roleLabel} {slot.model_label ? `· ${slot.model_label}` : ''}
        </div>
        {(slot.selected_session_title || slot.selected_session_id) && (
          <div className="text-[11px] text-[#64748B] truncate mt-0.5">
            Phiên: {slot.selected_session_title || slot.selected_session_id}
          </div>
        )}
        <div className="flex flex-wrap gap-1.5 mt-1">
          {slot.is_busy && <StatusPill text="Đang thực thi" tone="blue" />}
          {slot.needs_unknown_ack && <StatusPill text="Cần xác nhận Unknown" tone="amber" showDot={false} />}
          {slot.needs_ownership_reconcile && <StatusPill text="Cần đối soát khóa ghi" tone="amber" showDot={false} />}
        </div>
      </div>
      <ChevronRight className="w-4 h-4 text-[#94A3B8] shrink-0 mt-3" />
    </button>
  );
};

const QuotaBlock: React.FC<{ name: string; pct5h: number; pctWk: number; summary: string; color: string }> = ({
  name,
  pct5h,
  pctWk,
  summary,
  color,
}) => (
  <div className="flex flex-col gap-1.5 pt-2 border-t border-[#E2E8F0]">
    <div className="flex items-center justify-between gap-2">
      <span className="text-[13px] font-bold text-[#0F172A]">{name}</span>
      <span className="text-[11px] text-[#475569] truncate">{summary}</span>
    </div>
    <div className="grid grid-cols-2 gap-3">
      <MiniBar label="5 giờ" pct={pct5h} color={color} />
      <MiniBar label="Tuần" pct={pctWk} color={color} />
    </div>
  </div>
);

const MiniBar: React.FC<{ label: string; pct: number; color: string }> = ({ label, pct, color }) => {
  const valid = pct >= 0;
  const clamped = Math.max(0, Math.min(100, pct));
  const fill = clamped >= 85 ? '#DC2626' : clamped >= 65 ? '#D97706' : color;
  return (
    <div className="flex flex-col gap-1">
      <div className="flex justify-between text-[11px]">
        <span className="text-[#475569]">{label}</span>
        <span className="font-bold text-[#0F172A]">{valid ? `${clamped}%` : 'N/A'}</span>
      </div>
      <div className="h-1.5 rounded-full bg-[#F1F5F9] overflow-hidden">
        {valid && <div className="h-full rounded-full" style={{ width: `${Math.max(4, clamped)}%`, backgroundColor: fill }} />}
      </div>
    </div>
  );
};

const AgentDetailScreen: React.FC<{ slotId: string; onBack: () => void }> = ({ slotId, onBack }) => {
  const store = useBridgeStore();
  const [showSessions, setShowSessions] = useState(false);
  const [sessQuery, setSessQuery] = useState('');
  const [newLabel, setNewLabel] = useState('');

  const slot = store.state.slots.find((s) => s.slot_id.toLowerCase() === slotId.toLowerCase());
  const meta = slotIdentity(slotId, slot?.display_name, slot?.role_label);

  const sessions = useMemo(() => {
    const prov = (slot?.provider || (slotId === 'codex' ? 'codex' : 'agy')).toLowerCase();
    const list =
      prov === 'codex' ? store.state.discovered_sessions.codex_sessions : store.state.discovered_sessions.agy_sessions;
    const q = sessQuery.trim().toLowerCase();
    return q
      ? list.filter((s) => (s.title || '').toLowerCase().includes(q) || s.session_id.toLowerCase().includes(q))
      : list;
  }, [slot, slotId, store.state.discovered_sessions, sessQuery]);

  if (!slot) {
    return (
      <div className="p-4">
        <button type="button" onClick={onBack} className="text-[#2563EB] font-semibold">
          ‹ Quay lại
        </button>
        <div className="mt-4 text-[#64748B]">Không tìm thấy slot {slotId}.</div>
      </div>
    );
  }

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <div className="sticky top-0 z-20 bg-white border-b border-[#E2E8F0] safe-pt">
        <div className="h-[52px] px-2 flex items-center gap-2">
          <button
            type="button"
            onClick={onBack}
            className="inline-flex items-center gap-0.5 px-1.5 h-10 text-[#2563EB] font-semibold text-[14.5px]"
          >
            <ChevronLeft className="w-5 h-5" />
            Quay lại
          </button>
          <span className="text-[15.5px] font-bold text-[#0F172A] truncate">
            {meta.shortName} · Slot {meta.slotNumber}
          </span>
        </div>
      </div>

      <div className="flex-1 overflow-y-auto scroll-ios p-3.5 flex flex-col gap-3.5">
        <BridgeCard>
          <div className="flex items-center justify-between gap-2">
            <div>
              <div className="text-[16px] font-bold text-[#0F172A]">{meta.shortName}</div>
              <div className="text-[12px] text-[#475569]">
                {meta.roleLabel} {slot.model_label ? `· ${slot.model_label}` : ''}
              </div>
            </div>
            <StatusPill
              text={slot.is_connecting ? 'Đang nối...' : slot.is_connected ? 'Đã kết nối' : 'Ngắt kết nối'}
              tone={slot.is_connecting ? 'amber' : slot.is_connected ? 'green' : 'gray'}
            />
          </div>

          {slot.runtime_capabilities_label && (
            <div className="text-[11.5px] text-[#0F766E] bg-[#F0FDFA] p-2.5 rounded-xl border border-[#99F6E4]">
              {slot.runtime_capabilities_label}
            </div>
          )}

          {slot.error && (
            <div className="text-[12px] text-[#DC2626] bg-[#FEF2F2] p-2.5 rounded-xl border border-[#FECACA]">
              {slot.error}
            </div>
          )}

          <div className="grid grid-cols-2 gap-2">
            {slot.is_connected ? (
              <>
                <BusyButton
                  title="Kết nối lại"
                  variant="outline"
                  isBusy={store.isActionBusy(`reconn_${slot.slot_id}`)}
                  onClick={() =>
                    void store.dispatchCommand(`reconn_${slot.slot_id}`, 'reconnect_slot', { slot_id: slot.slot_id })
                  }
                />
                <BusyButton
                  title="Ngắt kết nối"
                  variant="danger"
                  isBusy={store.isActionBusy(`disc_${slot.slot_id}`)}
                  onClick={() =>
                    void store.dispatchCommand(`disc_${slot.slot_id}`, 'disconnect_slot', { slot_id: slot.slot_id })
                  }
                />
              </>
            ) : (
              <BusyButton
                title="Kết nối ngay"
                variant="primary"
                isBusy={store.isActionBusy(`conn_${slot.slot_id}`)}
                className="col-span-2"
                onClick={() =>
                  void store.dispatchCommand(`conn_${slot.slot_id}`, 'connect_slot', { slot_id: slot.slot_id })
                }
              />
            )}
          </div>

          {slot.needs_unknown_ack && (
            <BusyButton
              title="Xác nhận đối soát trạng thái Unknown"
              variant="amber"
              fullWidth
              isBusy={store.isActionBusy(`ack_${slot.slot_id}`)}
              onClick={() =>
                void store.dispatchCommand(`ack_${slot.slot_id}`, 'acknowledge_unknown', { slot_id: slot.slot_id })
              }
            />
          )}
          {slot.needs_ownership_reconcile && (
            <BusyButton
              title="Đối soát & Nhả khóa ghi thư mục"
              variant="amber"
              fullWidth
              isBusy={store.isActionBusy(`rec_own_${slot.slot_id}`)}
              onClick={() =>
                void store.dispatchCommand(`rec_own_${slot.slot_id}`, 'reconcile_ownership', { slot_id: slot.slot_id })
              }
            />
          )}
        </BridgeCard>

        <BridgeCard>
          <div className="text-[14px] font-bold text-[#0F172A]">Phiên làm việc hiện tại</div>
          <div className="text-[12.5px] font-mono text-[#334155] break-all bg-[#F8FAFC] p-2.5 rounded-xl border border-[#E2E8F0]">
            {slot.selected_session_title || slot.selected_session_id || '(Chưa gắn phiên nào)'}
          </div>
          <div className="grid grid-cols-2 gap-2">
            <BusyButton
              title="Chọn phiên có sẵn"
              variant="outline"
              onClick={() => {
                setShowSessions(true);
                void store.dispatchCommand('ref_sess', 'refresh_sessions', { provider: slot.provider || 'all' }, { successToast: '' });
              }}
            />
            <BusyButton
              title="Xem lịch sử chat"
              variant="primary"
              onClick={() => {
                store.setSelectedChannel(slot.slot_id);
                store.setInteractionOpenChannel(slot.slot_id);
                store.setSelectedTab(0);
              }}
            />
          </div>
          <div className="flex gap-2 pt-1">
            <input
              value={newLabel}
              onChange={(e) => setNewLabel(e.target.value)}
              placeholder="Tên phiên mới (tùy chọn)..."
              className="flex-1 rounded-xl border border-[#CBD5E1] px-3 py-2 text-[13px] focus:outline-none focus:border-[#2563EB]"
            />
            <BusyButton
              title="Tạo mới"
              icon={<Plus className="w-4 h-4" />}
              variant="emerald"
              isBusy={store.isActionBusy(`new_sess_${slot.slot_id}`)}
              onClick={() =>
                void store.dispatchCommand(`new_sess_${slot.slot_id}`, 'create_new_session', {
                  slot_id: slot.slot_id,
                  custom_label: newLabel.trim(),
                })
              }
            />
          </div>
        </BridgeCard>
      </div>

      <BottomSheet
        open={showSessions}
        title={`Chọn phiên cho ${meta.shortName}`}
        onClose={() => setShowSessions(false)}
      >
        <div className="flex items-center gap-2 px-3 py-2 rounded-xl bg-white border border-[#E2E8F0]">
          <Search className="w-4 h-4 text-[#64748B]" />
          <input
            value={sessQuery}
            onChange={(e) => setSessQuery(e.target.value)}
            placeholder="Tìm tên hoặc ID phiên..."
            className="flex-1 text-[13px] focus:outline-none"
          />
        </div>
        {sessions.length === 0 ? (
          <div className="text-[13px] text-[#64748B] text-center py-6">Chưa có phiên nào.</div>
        ) : (
          sessions.map((item) => (
            <div
              key={`${item.provider}:${item.session_id}`}
              className="bg-white border border-[#E2E8F0] rounded-xl p-3 flex items-center gap-2"
            >
              <button
                type="button"
                onClick={() =>
                  void store.dispatchCommand(
                    `fav_${item.session_id}`,
                    'toggle_favorite_session',
                    { provider: item.provider, session_id: item.session_id, title: item.title },
                    { successToast: '' },
                  )
                }
                className="p-1.5 text-[#D97706] shrink-0"
              >
                <Star className={`w-4 h-4 ${item.is_favorite ? 'fill-[#D97706]' : ''}`} />
              </button>
              <button
                type="button"
                onClick={() => {
                  void store.dispatchCommand(
                    `bind_${slot.slot_id}`,
                    'bind_existing_session',
                    { slot_id: slot.slot_id, session_id: item.session_id, title: item.title },
                    { onResponse: () => setShowSessions(false) },
                  );
                }}
                className="flex-1 min-w-0 text-left"
              >
                <div className="text-[13px] font-bold text-[#0F172A] truncate">{item.title || item.session_id}</div>
                <div className="text-[11px] font-mono text-[#64748B] truncate">{item.session_id}</div>
              </button>
            </div>
          ))
        )}
      </BottomSheet>
    </div>
  );
};
