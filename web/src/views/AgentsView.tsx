import React, { useMemo, useState } from 'react';
import {
  AlertTriangle,
  ArrowUpRight,
  ChevronLeft,
  ChevronRight,
  Lock,
  MessageSquare,
  Plus,
  QrCode,
  RefreshCw,
  ShieldCheck,
  Star,
  Trash2,
} from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { slotIdentity } from '../core/theme';
import type { MobileSlotDto } from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import {
  BottomSheet,
  BridgeCard,
  BusyButton,
  EmptyStateCard,
  SearchInputBar,
  SlotIcon,
  SlotIdentityChip,
  StatusPill,
} from '../components/UiAtoms';

export const AgentsView: React.FC = () => {
  const store = useBridgeStore();
  const detailSlotId = store.selectedAgentSlotId;
  const setDetailSlotId = store.setSelectedAgentSlotId;

  const slots = store.state.slots;
  const mainOrder = ['codex', 'hydrogen', 'neon', 'carbon', 'flexible'];
  const mainSlots = mainOrder
    .map((id) => slots.find((s) => s.slot_id.toLowerCase() === id))
    .filter((s): s is MobileSlotDto => Boolean(s));
  const agent6 = slots.find((s) => ['agent6', 'agent_6'].includes(s.slot_id.toLowerCase()));
  const orchestrators = slots.filter((s) => ['neon_orchestrator', 'carbon_orchestrator'].includes(s.slot_id.toLowerCase()));
  const primarySix = slots.filter((s) => !['neon_orchestrator', 'carbon_orchestrator'].includes(s.slot_id.toLowerCase()));
  const pendingApprovals = store.state.governance.approvals.filter((a) => a.status === 'pending');

  const attentionSlot = slots.find(
    (s) => s.needs_unknown_ack || s.needs_ownership_reconcile || Boolean(s.error) || s.pending_approval_count > 0,
  );
  const wfState = store.state.workflows.control_state.toLowerCase();
  const needsWriteApproval = wfState.includes('awaiting_write') || wfState.includes('write_approval');
  const needsMediation = wfState.includes('mediation') || wfState.includes('awaiting_codex');

  if (detailSlotId) {
    return <AgentDetailScreen slotId={detailSlotId} onBack={() => setDetailSlotId(null)} />;
  }

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3.5 min-w-0">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-[22px] font-bold text-[#0F172A]">Đặc vụ</h1>
            <p className="text-[12.5px] text-[#475569]">6 Slot chính, Orchestrator &amp; Hạn mức AI</p>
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
            {store.state.v4_capabilities && (
              <BridgeCard bg="#F8FBFF" border="#BFDBFE">
                <div className="flex items-center justify-between gap-2 mb-1.5">
                  <div className="text-[12.5px] font-bold text-[#1E3A8A]">Năng lực Host (V4.0)</div>
                  <StatusPill
                    text={store.state.v4_capabilities.desktop_gui_interactive ? 'GUI sẵn sàng' : 'Không có GUI'}
                    tone={store.state.v4_capabilities.desktop_gui_interactive ? 'green' : 'amber'}
                  />
                </div>
                <div className="grid grid-cols-2 sm:grid-cols-3 gap-1.5 text-[11px] text-[#334155]">
                  <div>Sol: <b>{store.state.v4_capabilities.codex_sol_available ? 'sẵn sàng' : 'chưa có'}</b></div>
                  <div>Luna Low: <b>{store.state.v4_capabilities.codex_luna_available ? 'sẵn sàng' : 'chưa có'}</b></div>
                  <div>Helium: <b>{store.state.v4_capabilities.agy_helium_available ? 'sẵn sàng' : 'chưa có'}</b></div>
                  <div>Neon: <b>{store.state.v4_capabilities.agy_neon_available ? 'sẵn sàng' : 'chưa có'}</b></div>
                  <div>Hydragon: <b>{store.state.v4_capabilities.agy_hydragon_available ? 'sẵn sàng' : 'chưa có'}</b></div>
                  <div>Carbon: <b>{store.state.v4_capabilities.agy_carbon_available ? 'sẵn sàng' : 'chưa có'}</b></div>
                </div>
              </BridgeCard>
            )}
            {attentionSlot && (
              <button
                type="button"
                onClick={() => setDetailSlotId(attentionSlot.slot_id)}
                className="w-full text-left"
              >
                <BridgeCard bg="#FEF3C7" border="#FDE68A">
                  <div className="flex items-center gap-2.5">
                    <AlertTriangle className="w-5 h-5 text-[#D97706] shrink-0" />
                    <div className="min-w-0 flex-1">
                      <div className="text-[13px] font-bold text-[#92400E]">
                        {attentionSlot.display_name || attentionSlot.slot_id} cần kiểm tra
                      </div>
                      <div className="text-[11.5px] text-[#78350F] truncate">
                        {attentionSlot.needs_unknown_ack
                          ? 'Cần xác nhận đối soát trạng thái Unknown'
                          : attentionSlot.needs_ownership_reconcile
                          ? 'Cần đối soát khóa ghi thư mục'
                          : attentionSlot.error || `${attentionSlot.pending_approval_count} yêu cầu đang chờ`}
                      </div>
                    </div>
                    <span className="text-[12px] font-bold text-[#2563EB] shrink-0 whitespace-nowrap">
                      Kiểm tra ›
                    </span>
                  </div>
                </BridgeCard>
              </button>
            )}

            {(pendingApprovals.length > 0 || needsWriteApproval || needsMediation) && (
              <BridgeCard bg="#FEF3C7" border="#FDE68A">
                <div className="flex items-start gap-2.5">
                  <ShieldCheck className="w-5 h-5 text-[#D97706] shrink-0 mt-0.5" />
                  <div className="flex-1 min-w-0 flex flex-col gap-2">
                    <div className="text-[13.5px] font-bold text-[#0F172A]">
                      Yêu cầu phê duyệt quyền &amp; điều phối
                    </div>

                    {needsWriteApproval && (
                      <div className="p-2.5 rounded-xl bg-white border border-[#FDE68A] flex flex-col gap-2">
                        <div className="text-[12.5px] font-bold text-[#0F172A]">
                          Quy trình {store.state.workflows.active_task_id} đang chờ cấp quyền ghi
                        </div>
                        <BusyButton
                          title="Phê duyệt quyền ghi cho lượt này"
                          variant="emerald"
                          fullWidth
                          isBusy={store.isActionBusy('apr_task_write')}
                          onClick={() =>
                            void store.dispatchCommand('apr_task_write', 'approve_task_write', {
                              task_id: store.state.workflows.active_task_id,
                            })
                          }
                        />
                      </div>
                    )}

                    {needsMediation && (
                      <div className="p-2.5 rounded-xl bg-white border border-[#FDE68A] flex flex-col gap-2">
                        <div className="text-[12.5px] font-bold text-[#0F172A]">
                          Cần phân xử điều phối cho {store.state.workflows.active_task_id}
                        </div>
                        <div className="grid grid-cols-2 gap-2">
                          <BusyButton
                            title={`Nhờ ${(store.state.settings?.coordinator_agent ?? 'codex').toLowerCase() === 'carbon' ? 'Carbon' : 'Codex'} phân xử`}
                            variant="primary"
                            isBusy={store.isActionBusy('res_codex')}
                            onClick={() =>
                              void store.dispatchCommand('res_codex', 'resolve_via_codex', {
                                task_id: store.state.workflows.active_task_id,
                              })
                            }
                          />
                          <BusyButton
                            title="Cấp quyền & Chạy lại"
                            variant="amber"
                            isBusy={store.isActionBusy('usr_grant')}
                            onClick={() =>
                              void store.dispatchCommand('usr_grant', 'user_grant_and_rerun', {
                                task_id: store.state.workflows.active_task_id,
                              })
                            }
                          />
                        </div>
                      </div>
                    )}

                    {pendingApprovals.map((apr) => (
                      <div
                        key={apr.approval_id}
                        className="p-2.5 rounded-xl bg-white border border-[#FDE68A] flex flex-col gap-2"
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span className="text-[12.5px] font-bold text-[#0F172A] truncate">
                            {apr.slot_name} · {apr.action_kind}
                          </span>
                          {apr.task_id && (
                            <span className="text-[10.5px] font-mono text-[#2563EB] shrink-0">{apr.task_id}</span>
                          )}
                        </div>
                        {apr.scope && (
                          <div className="text-[11px] font-mono text-[#475569] bg-[#F8FAFC] px-2 py-1 rounded break-all">
                            {apr.scope}
                          </div>
                        )}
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
                <div className="text-[12.5px] font-semibold text-[#475569] px-0.5">Khảo sát &amp; Phụ trợ (Helium)</div>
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
                  <div className="text-[11.5px] text-[#475569]">Codex Pro &amp; AGY Ultra</div>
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
      className="tap-scale shrink-0 w-full text-left bg-white border border-[#E2E8F0] rounded-[14px] p-3 flex items-start gap-3 active:bg-[#F8FAFC]"
    >
      <div className="relative shrink-0">
        <SlotIcon slotId={slot.slot_id} size="md" />
        {(slot.is_connected || slot.is_busy) && (
          <span
            className="w-3 h-3 rounded-full border-2 border-white absolute bottom-0 right-0"
            style={{ backgroundColor: slot.is_busy ? '#2563EB' : '#16A34A' }}
          />
        )}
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
        {slot.current_assignment && (
          <div className="text-[11px] text-[#2563EB] font-medium truncate mt-0.5">
            Đang phụ trách: {slot.current_assignment}
          </div>
        )}
        {(slot.selected_session_title || slot.selected_session_id) && (
          <div className="text-[11px] text-[#64748B] truncate mt-0.5">
            Phiên: {slot.selected_session_title || slot.selected_session_id}
          </div>
        )}
        <div className="flex flex-wrap gap-1.5 mt-1">
          {slot.is_busy && <StatusPill text="Đang thực thi" tone="blue" />}
          {slot.pending_approval_count > 0 && (
            <StatusPill text={`Chờ duyệt: ${slot.pending_approval_count}`} tone="amber" />
          )}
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
  const isOrchestrator =
    Boolean(slot?.is_orchestrator) ||
    ['neon_orchestrator', 'carbon_orchestrator'].includes(slotId.toLowerCase());
  const isFlexible = slotId.toLowerCase() === 'flexible';

  const heldOwnerships = useMemo(
    () =>
      store.state.governance.ownerships.filter(
        (o) => o.holder_slot.toLowerCase() === slotId.toLowerCase(),
      ),
    [store.state.governance.ownerships, slotId],
  );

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
            className="inline-flex items-center gap-0.5 px-1.5 h-10 text-[#2563EB] font-semibold text-[14.5px] shrink-0"
          >
            <ChevronLeft className="w-5 h-5" />
            Quay lại
          </button>
          <SlotIcon slotId={slot.slot_id} size="sm" />
          <span className="text-[15.5px] font-bold text-[#0F172A] truncate">
            {meta.shortName} · Slot {meta.slotNumber}
          </span>
        </div>
      </div>

      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3.5 min-w-0">
        <BridgeCard>
          <div className="flex items-start justify-between gap-2">
            <div className="flex items-center gap-2.5 min-w-0">
              <SlotIcon slotId={slot.slot_id} size="md" />
              <div className="min-w-0">
                <div className="text-[16px] font-bold text-[#0F172A] truncate">{meta.shortName}</div>
                <div className="text-[12px] text-[#475569] truncate">
                  {meta.roleLabel} {slot.model_label ? `· ${slot.model_label}` : ''}
                </div>
              </div>
            </div>
            <StatusPill
              text={slot.is_connecting ? 'Đang nối...' : slot.is_connected ? 'Đã kết nối' : 'Ngắt kết nối'}
              tone={slot.is_connecting ? 'amber' : slot.is_connected ? 'green' : 'gray'}
              className="shrink-0"
            />
          </div>

          {slot.current_assignment && (
            <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[12px] break-words [overflow-wrap:anywhere]">
              <span className="font-bold text-[#2563EB]">Nhiệm vụ hiện tại: </span>
              <span className="text-[#0F172A]">{slot.current_assignment}</span>
            </div>
          )}

          {slot.runtime_capabilities_label && (
            <div className="text-[11.5px] text-[#0F766E] bg-[#F0FDFA] p-2.5 rounded-xl border border-[#99F6E4] break-words [overflow-wrap:anywhere]">
              {slot.runtime_capabilities_label}
            </div>
          )}

          {slot.error && (
            <div className="text-[12px] text-[#DC2626] bg-[#FEF2F2] p-2.5 rounded-xl border border-[#FECACA] break-words [overflow-wrap:anywhere]">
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

          {isFlexible && (
            <BusyButton
              title="Xóa ngữ cảnh Slot Linh hoạt"
              icon={<Trash2 className="w-4 h-4" />}
              variant="outline"
              fullWidth
              isBusy={store.isActionBusy('clr_flex')}
              onClick={() =>
                void store.dispatchCommand('clr_flex', 'clear_flexible_context', { slot_id: slot.slot_id })
              }
            />
          )}
        </BridgeCard>

        {isOrchestrator && (
          <BridgeCard bg="#F0FDFA" border="#99F6E4">
            <div className="text-[14px] font-bold text-[#0F766E]">Điều phối &amp; Phục hồi phiên Orchestrator</div>
            <div className="text-[12px] text-[#334155]">
              {slot.active_recovery_workflow_id
                ? `Đang phục hồi: ${slot.active_recovery_workflow_id} · Phiên ${slot.active_recovery_session_id || 'mới'}`
                : 'Sẵn sàng tiếp nhận nhiệm vụ phục hồi hoặc kiểm chứng thực tế từ Flowcard.'}
            </div>
            <div className="grid grid-cols-2 gap-2">
              <BusyButton
                title="Tạo & kết nối"
                icon={<Plus className="w-3.5 h-3.5" />}
                variant="teal"
                isBusy={store.isActionBusy(`orc_conn_${slot.slot_id}`)}
                onClick={() =>
                  void store.dispatchCommand(`orc_conn_${slot.slot_id}`, 'v31_connect_orchestrator', {
                    slot_id: slot.slot_id,
                    role: slot.slot_id.includes('carbon') ? 'carbon' : 'neon',
                  })
                }
              />
              <BusyButton
                title="Khôi phục phiên"
                icon={<RefreshCw className="w-3.5 h-3.5" />}
                variant="outline"
                isBusy={store.isActionBusy(`orc_rec_${slot.slot_id}`)}
                onClick={() =>
                  void store.dispatchCommand(`orc_rec_${slot.slot_id}`, 'v31_recover_orchestrator', {
                    slot_id: slot.slot_id,
                    recovery_session_id: slot.active_recovery_session_id || '',
                  })
                }
              />
            </div>
            <div className="grid grid-cols-2 gap-2">
              <BusyButton
                title="Mở lịch sử"
                icon={<MessageSquare className="w-3.5 h-3.5" />}
                variant="outline"
                onClick={() => store.navigateToOrchestratorHistory(slot.slot_id)}
              />
              {slot.active_recovery_workflow_id && (
                <BusyButton
                  title="Về Flowcard"
                  icon={<ArrowUpRight className="w-3.5 h-3.5" />}
                  variant="primary"
                  onClick={() => store.navigateToWorkflowStep(slot.active_recovery_workflow_id!)}
                />
              )}
            </div>
          </BridgeCard>
        )}

        {heldOwnerships.length > 0 && (
          <BridgeCard>
            <div className="flex items-center gap-1.5 text-[14px] font-bold text-[#0F172A]">
              <Lock className="w-4 h-4 text-[#D97706]" />
              Khóa ghi đang nắm giữ ({heldOwnerships.length})
            </div>
            {heldOwnerships.map((own) => (
              <div key={own.ownership_id} className="p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0] text-[11.5px]">
                <div className="flex items-center justify-between gap-2 font-bold text-[#0F172A]">
                  <span className="font-mono">{own.task_id || own.ownership_id}</span>
                  <StatusPill text={own.state || own.mode} tone="amber" showDot={false} />
                </div>
                {own.path_scope.length > 0 && (
                  <div className="font-mono text-[#475569] mt-1 break-all">
                    {own.path_scope.join(', ')}
                  </div>
                )}
              </div>
            ))}
          </BridgeCard>
        )}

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
              className="flex-1 rounded-xl border border-[#CBD5E1] bg-white px-3 py-2 text-[13px] focus:outline-none focus:border-[#2563EB]"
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
        <SearchInputBar
          value={sessQuery}
          onChange={setSessQuery}
          placeholder="Tìm tên hoặc ID phiên..."
        />
        {sessions.length === 0 ? (
          <div className="text-[13px] text-[#64748B] text-center py-6">Chưa có phiên nào.</div>
        ) : (
          sessions.map((item) => {
            const boundSlot = item.bound_slot_id || item.assigned_slot || '';
            const boundElsewhere = Boolean(boundSlot) && boundSlot.toLowerCase() !== slot.slot_id.toLowerCase();
            return (
              <div
                key={`${item.provider}:${item.session_id}`}
                className="shrink-0 bg-white border border-[#E2E8F0] rounded-xl p-3 flex items-start gap-2"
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
                  disabled={boundElsewhere}
                  onClick={() => {
                    void store.dispatchCommand(
                      `bind_${slot.slot_id}`,
                      'bind_existing_session',
                      { slot_id: slot.slot_id, session_id: item.session_id, title: item.title },
                      { onResponse: () => setShowSessions(false) },
                    );
                  }}
                  className={`flex-1 min-w-0 text-left flex flex-col gap-0.5 ${boundElsewhere ? 'opacity-60' : ''}`}
                >
                  <div className="text-[13px] font-bold text-[#0F172A] truncate">{item.title || item.session_id}</div>
                  <div className="text-[11px] font-mono text-[#64748B] truncate">{item.session_id}</div>
                  {item.cwd && <div className="text-[10.5px] font-mono text-[#475569] truncate">{item.cwd}</div>}
                  <div className="flex flex-wrap gap-1 mt-1">
                    {boundElsewhere && (
                      <SlotIdentityChip slotId={boundSlot} label={`Đang gắn ở ${boundSlot}`} compact />
                    )}
                    {(item.updated_at || item.last_updated_at) && (
                      <span className="text-[10px] text-[#94A3B8]">{item.updated_at || item.last_updated_at}</span>
                    )}
                  </div>
                </button>
              </div>
            );
          })
        )}
      </BottomSheet>
    </div>
  );
};
