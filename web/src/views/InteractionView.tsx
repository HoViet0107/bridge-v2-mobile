import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  ArrowDown,
  ArrowUp,
  Atom,
  Bolt,
  ChevronLeft,
  ChevronRight,
  Copy,
  FileText,
  GitBranch,
  Globe,
  Layers,
  Lightbulb,
  Loader2,
  Lock,
  MessageSquare,
  QrCode,
  Search,
  ShieldCheck,
  Sparkles,
  Square,
  Wrench,
  X,
} from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { slotIdentity, toneColors } from '../core/theme';
import type { MobileChatMessageDto, MobilePlanCardDto, MobileSlotDto } from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import { MarkdownView } from '../components/MarkdownView';
import { BottomSheet, BridgeCard, BusyButton, EmptyStateCard, StatusPill } from '../components/UiAtoms';

const SlotIcon: React.FC<{ slotId: string; size?: number; color?: string }> = ({ slotId, size = 18, color }) => {
  const k = slotId.toLowerCase();
  const props = { size, style: color ? { color } : undefined };
  if (k === 'group') return <MessageSquare {...props} />;
  if (k === 'codex') return <Sparkles {...props} />;
  if (k === 'hydrogen') return <Search {...props} />;
  if (k === 'neon') return <Bolt {...props} />;
  if (k === 'carbon') return <ShieldCheck {...props} />;
  if (k === 'agent6' || k === 'helium') return <Atom {...props} />;
  if (k === 'neon_orchestrator') return <Wrench {...props} />;
  if (k === 'carbon_orchestrator') return <ShieldCheck {...props} />;
  return <Layers {...props} />;
};

export const InteractionView: React.FC = () => {
  const store = useBridgeStore();
  const [search, setSearch] = useState('');

  if (store.interactionOpenChannel) {
    return (
      <InteractionThreadView
        channelId={store.interactionOpenChannel}
        onBack={() => store.setInteractionOpenChannel(null)}
        onGoGeneral={() => {
          store.setSelectedChannel('group');
          store.setInteractionOpenChannel('group');
        }}
      />
    );
  }

  const slots = store.state.slots;
  const slotFor = (id: string): MobileSlotDto | undefined =>
    slots.find((s) => s.slot_id.toLowerCase() === id.toLowerCase());

  const pendingPlans = (() => {
    const seen = new Set<string>();
    for (const m of store.state.group_messages) {
      if (m.plan_card && !m.plan_card.linked_task_id) seen.add(m.plan_card.plan_uid);
    }
    const codex = slotFor('codex');
    if (codex) {
      for (const m of codex.messages) {
        if (m.plan_card && !m.plan_card.linked_task_id) seen.add(m.plan_card.plan_uid);
      }
    }
    return seen.size;
  })();

  const orderedIds = ['codex', 'hydrogen', 'neon', 'carbon', 'flexible'];
  for (const oid of ['neon_orchestrator', 'carbon_orchestrator']) {
    if ((slotFor(oid)?.messages.length ?? 0) > 0) orderedIds.push(oid);
  }
  orderedIds.push('agent6');

  const q = search.trim().toLowerCase();
  const filteredSlots = q
    ? orderedIds.filter((sid) => {
        const sl = slotFor(sid);
        const meta = slotIdentity(sid, sl?.display_name, sl?.role_label);
        return (
          meta.shortName.toLowerCase().includes(q) ||
          meta.roleLabel.toLowerCase().includes(q) ||
          (sl?.messages.some((m) => m.body.toLowerCase().includes(q) || m.author.toLowerCase().includes(q)) ?? false)
        );
      })
    : orderedIds;

  const groupMatches =
    !q ||
    'kênh chung group nhóm phối hợp'.includes(q) ||
    store.state.group_messages.some((m) => m.body.toLowerCase().includes(q) || m.author.toLowerCase().includes(q));

  const activeWf =
    store.state.workflows.tasks.find((t) => t.task_id === store.state.workflows.active_task_id) ??
    store.state.workflows.tasks[0];

  const openChannel = (id: string) => {
    store.setSelectedChannel(id);
    store.setInteractionOpenChannel(id);
  };

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto scroll-ios p-3.5 flex flex-col gap-3.5">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-[22px] font-bold text-[#0F172A] leading-tight">Tương tác</h1>
            <p className="text-[12.5px] text-[#475569]">Trao đổi nhóm và xem lịch sử từng Agent</p>
          </div>
          {pendingPlans > 0 && <StatusPill text={`${pendingPlans} kế hoạch chờ`} tone="amber" />}
        </div>

        <div className="flex items-center gap-2 px-3 py-2 rounded-xl bg-white border border-[#E2E8F0]">
          <Search className="w-4 h-4 text-[#64748B] shrink-0" />
          <input
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Tìm kênh, agent hoặc nội dung tin nhắn..."
            className="flex-1 text-[13.5px] bg-transparent focus:outline-none text-[#0F172A]"
          />
          {search && (
            <button type="button" onClick={() => setSearch('')} className="text-[#64748B]">
              <X className="w-4 h-4" />
            </button>
          )}
        </div>

        {!store.endpoint && (
          <BridgeCard bg="#FEF3C7" border="#FDE68A">
            <div className="flex items-center gap-3">
              <QrCode className="w-6 h-6 text-[#D97706] shrink-0" />
              <div className="flex-1 min-w-0">
                <div className="text-[14px] font-bold text-[#0F172A]">Chưa ghép nối với Bridge PC</div>
                <div className="text-[12px] text-[#475569]">
                  Quét mã QR hoặc chụp ảnh QR trên Bridge V2 PC để đồng bộ hội thoại và phê duyệt.
                </div>
              </div>
              <button
                type="button"
                onClick={() => store.setShowPairingSheet(true)}
                className="px-3 py-2 rounded-full bg-[#2563EB] text-white text-[12px] font-bold shrink-0"
              >
                Ghép nối
              </button>
            </div>
          </BridgeCard>
        )}

        {activeWf && (
          <button
            type="button"
            onClick={() => store.navigateToWorkflowStep(activeWf.task_id)}
            className="w-full text-left bg-white border border-[#E2E8F0] rounded-[14px] p-3 flex items-center gap-2.5 active:bg-[#F8FAFC]"
          >
            <div
              className="w-8 h-8 rounded-full flex items-center justify-center shrink-0"
              style={{ backgroundColor: toneColors(activeWf.state_tone).bg }}
            >
              <GitBranch className="w-4 h-4" style={{ color: toneColors(activeWf.state_tone).fg }} />
            </div>
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-1.5">
                <span className="text-[12px] font-bold text-[#0F172A] truncate">
                  {activeWf.created_at_label || activeWf.task_id}
                </span>
                <StatusPill text={activeWf.state_label || 'Đang theo dõi'} tone={activeWf.state_tone || 'gray'} showDot={false} />
              </div>
              <div className="text-[12px] text-[#475569] truncate">{activeWf.title || activeWf.objective}</div>
            </div>
            <div className="text-right shrink-0">
              <div className="text-[11px] font-bold text-[#0F172A]">
                {activeWf.completed_steps}/{Math.max(activeWf.total_steps, 1)} bước
              </div>
              <div className="text-[11px] font-semibold text-[#2563EB]">Mở ›</div>
            </div>
          </button>
        )}

        {groupMatches && (
          <div className="flex flex-col gap-2">
            <div className="text-[12.5px] font-semibold text-[#475569] px-0.5">Nhóm phối hợp</div>
            <ChannelRowCard
              channelId="group"
              title="Kênh Chung — Codex"
              subtitle="Nhóm phối hợp 8 Agent · Kênh gửi yêu cầu duy nhất"
              lastMsg={store.state.group_messages[store.state.group_messages.length - 1]}
              badge={pendingPlans > 0 ? `${pendingPlans} kế hoạch mới` : undefined}
              badgeTone="amber"
              isBusy={slots.some((s) => s.is_busy)}
              isConnected={Boolean(store.endpoint)}
              hasDraft={Boolean(store.getDraft('group').trim())}
              onClick={() => openChannel('group')}
            />
          </div>
        )}

        {filteredSlots.length > 0 ? (
          <div className="flex flex-col gap-2">
            <div className="text-[12.5px] font-semibold text-[#475569] px-0.5">Kênh riêng từng Agent (Chỉ đọc)</div>
            {filteredSlots.map((sid) => {
              const sl = slotFor(sid);
              const meta = slotIdentity(sid, sl?.display_name, sl?.role_label);
              const badge =
                sid === 'codex' && pendingPlans > 0
                  ? `${pendingPlans} kế hoạch chờ`
                  : (sl?.pending_approval_count ?? 0) > 0
                  ? `Chờ duyệt: ${sl?.pending_approval_count}`
                  : sid === 'neon_orchestrator' || sid === 'carbon_orchestrator'
                  ? 'Orchestrator · Chỉ đọc'
                  : 'Lịch sử chỉ đọc';
              return (
                <ChannelRowCard
                  key={sid}
                  channelId={sid}
                  title={`${meta.shortName} · Slot ${meta.slotNumber}`}
                  subtitle={sl?.current_assignment || meta.roleLabel}
                  lastMsg={sl?.messages[sl.messages.length - 1]}
                  badge={badge}
                  badgeTone={badge.includes('chờ') || badge.includes('Chờ') ? 'amber' : 'gray'}
                  isBusy={sl?.is_busy ?? false}
                  isConnected={sl?.is_connected ?? false}
                  hasDraft={false}
                  onClick={() => openChannel(sid)}
                />
              );
            })}
          </div>
        ) : (
          !groupMatches && (
            <EmptyStateCard
              icon={<Search className="w-7 h-7" />}
              title="Không tìm thấy kênh phù hợp"
              message="Thử từ khóa khác như Codex, Neon, Carbon, Hydrogen hoặc xóa bộ lọc."
              actionLabel="Xóa bộ lọc"
              onAction={() => setSearch('')}
            />
          )
        )}
      </div>
    </div>
  );
};

const ChannelRowCard: React.FC<{
  channelId: string;
  title: string;
  subtitle: string;
  lastMsg?: MobileChatMessageDto;
  badge?: string;
  badgeTone: string;
  isBusy: boolean;
  isConnected: boolean;
  hasDraft: boolean;
  onClick: () => void;
}> = ({ channelId, title, subtitle, lastMsg, badge, badgeTone, isBusy, isConnected, hasDraft, onClick }) => {
  const isGroup = channelId === 'group';
  const meta = slotIdentity(channelId);
  const fg = isGroup ? '#2563EB' : meta.fg;
  const bg = isGroup ? '#EFF6FF' : meta.bg;

  const preview = lastMsg
    ? (lastMsg.report_summary_headline || lastMsg.body.replace(/\s+/g, ' ')).slice(0, 140)
    : 'Chưa có tin nhắn trong phiên hiện tại.';

  return (
    <button
      type="button"
      onClick={onClick}
      className="shrink-0 w-full text-left bg-white border border-[#E2E8F0] rounded-[16px] p-3 flex items-start gap-3 active:bg-[#F8FAFC]"
    >
      <div className="relative shrink-0">
        <div className="w-11 h-11 rounded-full flex items-center justify-center" style={{ backgroundColor: bg }}>
          <SlotIcon slotId={channelId} size={19} color={fg} />
        </div>
        {(isConnected || isBusy) && (
          <span
            className="w-3 h-3 rounded-full border-2 border-white absolute bottom-0 right-0"
            style={{ backgroundColor: isBusy ? '#D97706' : '#16A34A' }}
          />
        )}
      </div>
      <div className="min-w-0 flex-1">
        <div className="flex items-baseline justify-between gap-2">
          <div className="text-[14.5px] font-bold text-[#0F172A] truncate">{title}</div>
          {lastMsg?.sent_time_label && (
            <div className="text-[10.5px] text-[#64748B] shrink-0">{lastMsg.sent_time_label}</div>
          )}
        </div>
        <div className="text-[11.5px] text-[#475569] truncate">{subtitle}</div>
        <div className="text-[12.5px] text-[#475569] line-clamp-2 mt-0.5">
          {lastMsg ? <><b className="text-[#334155]">{lastMsg.author}:</b> {preview}</> : preview}
        </div>
        <div className="flex flex-wrap gap-1.5 mt-1.5">
          {isBusy && <StatusPill text="Đang xử lý..." tone="blue" />}
          {badge && <StatusPill text={badge} tone={badgeTone} showDot={badgeTone === 'amber'} />}
          {hasDraft && <StatusPill text="Bản nháp" tone="amber" showDot={false} />}
        </div>
      </div>
      <ChevronRight className="w-4 h-4 text-[#94A3B8] shrink-0 mt-3" />
    </button>
  );
};

const InteractionThreadView: React.FC<{
  channelId: string;
  onBack: () => void;
  onGoGeneral: () => void;
}> = ({ channelId, onBack, onGoGeneral }) => {
  const store = useBridgeStore();
  const isGroup = channelId === 'group';
  const currentSlot = isGroup
    ? store.state.slots.find((s) => s.slot_id === 'codex')
    : store.state.slots.find((s) => s.slot_id.toLowerCase() === channelId.toLowerCase());
  const identity = slotIdentity(channelId, currentSlot?.display_name, currentSlot?.role_label);
  const messages = isGroup ? store.state.group_messages : currentSlot?.messages ?? [];
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const [atBottom, setAtBottom] = useState(true);
  const [activePlan, setActivePlan] = useState<{ plan: MobilePlanCardDto; msg: MobileChatMessageDto } | null>(null);

  const firstPendingPlan = useMemo(() => {
    for (let i = messages.length - 1; i >= 0; i--) {
      const p = messages[i].plan_card;
      if (p && !p.linked_task_id) return { plan: p, msg: messages[i] };
    }
    return null;
  }, [messages]);

  const activeWf =
    store.state.workflows.tasks.find((t) => t.task_id === store.state.workflows.active_task_id) ??
    store.state.workflows.tasks[0];

  const isBusy = isGroup
    ? store.state.slots.some((s) => s.is_busy || s.is_cancelling)
    : Boolean(currentSlot?.is_busy || currentSlot?.is_cancelling);

  useEffect(() => {
    if (store.pendingFocusPlanUid) {
      const hit = messages.find((m) => m.plan_card?.plan_uid === store.pendingFocusPlanUid);
      if (hit?.plan_card) {
        setActivePlan({ plan: hit.plan_card, msg: hit });
        store.clearPendingFocusPlan();
      }
    }
  }, [messages, store]);

  useEffect(() => {
    if (atBottom && scrollRef.current) {
      scrollRef.current.scrollTop = scrollRef.current.scrollHeight;
    }
  }, [messages.length, atBottom]);

  const draft = store.getDraft(channelId);

  const sendMessage = () => {
    const text = draft.trim();
    if (!text || !store.endpoint) return;
    store.setDraft(channelId, '');
    setAtBottom(true);
    void store.dispatchCommand('send_msg_codex', 'send_message', {
      target: 'group',
      text,
      ask_plan: store.chatMode === 'plan',
      chat_mode: store.chatMode,
      survey_target: store.surveyTarget,
    });
  };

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
            <span>Quay lại</span>
          </button>
          <div className="min-w-0 flex-1">
            <div className="text-[14.5px] font-bold text-[#0F172A] truncate">
              {isGroup ? 'Kênh Chung — Codex' : `${identity.shortName} · Slot ${identity.slotNumber}`}
            </div>
            <div className="text-[11px] text-[#475569] truncate">
              {isGroup ? 'Nhóm phối hợp 8 Agent' : identity.roleLabel}
            </div>
          </div>
          {activeWf && (
            <button
              type="button"
              onClick={() => store.navigateToWorkflowStep(activeWf.task_id)}
              className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-full bg-[#EFF6FF] border border-[#BFDBFE] text-[#2563EB] text-[11px] font-mono font-bold shrink-0"
            >
              <GitBranch className="w-3 h-3" />
              {activeWf.task_id}
            </button>
          )}
        </div>
      </div>

      {(channelId === 'neon_orchestrator' || channelId === 'carbon_orchestrator') && (
        <div className="px-3 py-2 bg-[#F0FDFA] border-b border-[#99F6E4] flex items-center justify-between gap-2">
          <div className="min-w-0">
            <div className="text-[12px] font-bold text-[#0F766E]">Kênh thực thi Orchestrator (Chỉ đọc)</div>
            <div className="text-[10.5px] text-[#475569] truncate">
              {currentSlot?.active_recovery_workflow_id
                ? `Phiên ${currentSlot.active_recovery_session_id} · ${currentSlot.active_recovery_workflow_id}`
                : 'Nhận nhiệm vụ tự động từ Flowcard.'}
            </div>
          </div>
          {currentSlot?.active_recovery_workflow_id && (
            <button
              type="button"
              onClick={() => store.navigateToWorkflowStep(currentSlot.active_recovery_workflow_id!)}
              className="px-2.5 py-1 rounded-full bg-[#0F766E] text-white text-[11px] font-bold shrink-0"
            >
              Quay lại Flowcard
            </button>
          )}
        </div>
      )}

      {isGroup && firstPendingPlan && (
        <button
          type="button"
          onClick={() => setActivePlan(firstPendingPlan)}
          className="px-3 py-2 bg-[#FEF3C7] border-b border-[#FDE68A] flex items-center gap-2 text-left"
        >
          <FileText className="w-4 h-4 text-[#D97706] shrink-0" />
          <div className="min-w-0 flex-1">
            <div className="text-[12px] font-bold text-[#0F172A] truncate">
              Kế hoạch chờ duyệt: {firstPendingPlan.plan.title}
            </div>
            <div className="text-[11px] text-[#475569]">Chạm để xem bước và duyệt bắt đầu</div>
          </div>
          <span className="text-[12px] font-bold text-[#2563EB] shrink-0">Xem ›</span>
        </button>
      )}

      <div className="relative flex-1 min-h-0">
        <div
          ref={scrollRef}
          onScroll={(e) => {
            const el = e.currentTarget;
            setAtBottom(el.scrollHeight - el.scrollTop - el.clientHeight < 90);
          }}
          className="h-full overflow-y-auto scroll-ios p-3 flex flex-col gap-3"
        >
          {(isGroup
            ? Boolean(store.state.group_history_has_more) ||
              store.state.slots.some((s) => s.history_has_more)
            : Boolean(currentSlot?.history_has_more)) && (
            <button
              type="button"
              onClick={() =>
                void store.dispatchCommand(
                  `older_${isGroup ? 'group' : currentSlot!.slot_id}`,
                  'load_older_history',
                  {
                    slot_id: isGroup ? 'group' : currentSlot!.slot_id,
                  },
                )
              }
              className="shrink-0 self-center px-3 py-1.5 rounded-full bg-white border border-[#E2E8F0] text-[12px] font-semibold text-[#475569]"
            >
              {store.isActionBusy(`older_${isGroup ? 'group' : currentSlot!.slot_id}`)
                ? 'Đang tải...'
                : '↑ Tải thêm tin nhắn cũ'}
            </button>
          )}

          {messages.length === 0 ? (
            <EmptyStateCard
              icon={<SlotIcon slotId={channelId} size={28} />}
              title={isGroup ? 'Kênh Chung chưa có tin nhắn' : `${identity.shortName} chưa có lịch sử`}
              message={
                isGroup
                  ? 'Chọn chế độ Trao đổi, Khảo sát (Tự động / Hydrogen / Helium) hoặc Lập kế hoạch rồi gửi yêu cầu.'
                  : 'Kênh này chỉ hiển thị lịch sử. Vui lòng gửi yêu cầu mới tại Kênh Chung — Codex.'
              }
            />
          ) : (
            messages.map((m, idx) => (
              <MessageBubble
                key={m.message_uid || String(m.id)}
                msg={m}
                isGroup={isGroup}
                isOlder={idx < messages.length - 4}
                onOpenPlan={(plan, msg) => setActivePlan({ plan, msg })}
              />
            ))
          )}
        </div>

        {!atBottom && messages.length > 0 && (
          <button
            type="button"
            onClick={() => {
              setAtBottom(true);
              if (scrollRef.current) scrollRef.current.scrollTop = scrollRef.current.scrollHeight;
            }}
            className="absolute bottom-3 right-3 px-3 py-2 rounded-full bg-[#2563EB] text-white text-[12px] font-bold shadow-lg inline-flex items-center gap-1"
          >
            <ArrowDown className="w-3.5 h-3.5" />
            Xuống tin mới
          </button>
        )}
      </div>

      {!isGroup ? (
        <div className="bg-white border-t border-[#E2E8F0] px-3.5 py-3 flex items-center gap-2 safe-pb">
          <Lock className="w-4 h-4 text-[#64748B] shrink-0" />
          <span className="text-[12px] text-[#475569] flex-1">
            Kênh lịch sử chỉ đọc. Gửi yêu cầu tại Kênh chung — Codex.
          </span>
          <button
            type="button"
            onClick={onGoGeneral}
            className="text-[12px] font-bold text-[#2563EB] whitespace-nowrap shrink-0"
          >
            Kênh chung
          </button>
        </div>
      ) : (
        <div className="bg-white border-t border-[#E2E8F0] pt-2 px-3 pb-2.5 flex flex-col gap-2 safe-pb">
          <div className="flex gap-1.5 overflow-x-auto no-scrollbar">
            {[
              { id: 'exchange' as const, label: 'Trao đổi' },
              { id: 'survey' as const, label: 'Khảo sát' },
              { id: 'plan' as const, label: 'Lập kế hoạch' },
            ].map((m) => (
              <button
                key={m.id}
                type="button"
                onClick={() => {
                  store.setChatMode(m.id);
                  if (m.id === 'survey') {
                    store.setSurveyTarget('auto');
                    void store.dispatchCommand('survey_target', 'v31_set_survey_target', { survey_target: 'auto' }, { successToast: '' });
                  }
                }}
                className={`px-3 py-1.5 rounded-full text-[11.5px] font-bold border whitespace-nowrap ${
                  store.chatMode === m.id
                    ? 'bg-[#2563EB] text-white border-[#2563EB]'
                    : 'bg-[#F1F5F9] text-[#0F172A] border-[#E2E8F0]'
                }`}
              >
                {m.label}
              </button>
            ))}
          </div>

          {store.chatMode === 'survey' && (
            <div className="flex items-center gap-1.5 overflow-x-auto no-scrollbar">
              <span className="text-[11px] font-semibold text-[#475569] shrink-0">Khảo sát bằng:</span>
              {[
                { id: 'auto' as const, label: 'Tự động' },
                { id: 'hydrogen' as const, label: '02 · Hydrogen' },
                { id: 'helium' as const, label: '06 · Helium' },
              ].map((opt) => {
                const online =
                  opt.id === 'hydrogen'
                    ? Boolean(store.state.slots.find((s) => s.slot_id === 'hydrogen')?.is_connected)
                    : opt.id === 'helium'
                    ? Boolean(store.state.slots.find((s) => s.slot_id === 'agent6')?.is_connected)
                    : store.state.slots.some((s) => (s.slot_id === 'hydrogen' || s.slot_id === 'agent6') && s.is_connected);
                const sel = store.surveyTarget === opt.id;
                return (
                  <button
                    key={opt.id}
                    type="button"
                    onClick={() => {
                      store.setSurveyTarget(opt.id);
                      void store.dispatchCommand('survey_target', 'v31_set_survey_target', { survey_target: opt.id }, { successToast: '' });
                    }}
                    className={`inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-[11px] font-bold border whitespace-nowrap ${
                      sel
                        ? 'bg-[#ECFEFF] text-[#0E7490] border-[#0891B2]'
                        : 'bg-[#F1F5F9] text-[#0F172A] border-[#E2E8F0]'
                    }`}
                  >
                    <span className="w-1.5 h-1.5 rounded-full" style={{ backgroundColor: online ? '#16A34A' : '#94A3B8' }} />
                    {opt.label}
                  </button>
                );
              })}
            </div>
          )}

          {store.state.v31_mode_suggestion && ['survey', 'plan'].includes(store.state.v31_mode_suggestion) && (
            <div className="flex items-center gap-2 px-2.5 py-1.5 rounded-lg bg-[#EFF6FF] border border-[#BFDBFE]">
              <Lightbulb className="w-3.5 h-3.5 text-[#2563EB] shrink-0" />
              <span className="text-[11.5px] font-medium text-[#2563EB] flex-1 truncate">
                Gợi ý chế độ: {store.state.v31_mode_suggestion === 'survey' ? 'Khảo sát' : 'Lập kế hoạch'}
              </span>
              <button
                type="button"
                onClick={() => {
                  const s = store.state.v31_mode_suggestion as 'survey' | 'plan';
                  store.setChatMode(s);
                  if (s === 'survey') {
                    store.setSurveyTarget('auto');
                    void store.dispatchCommand('survey_target', 'v31_set_survey_target', { survey_target: 'auto' }, { successToast: '' });
                  }
                }}
                className="px-2.5 py-0.5 rounded-full bg-[#2563EB] text-white text-[11px] font-bold shrink-0"
              >
                Chuyển
              </button>
            </div>
          )}

          <div className="flex items-end gap-2">
            <textarea
              value={draft}
              onChange={(e) => store.setDraft(channelId, e.target.value)}
              rows={1}
              placeholder={
                store.chatMode === 'plan'
                  ? 'Mô tả yêu cầu để Codex lập kế hoạch...'
                  : store.chatMode === 'survey'
                  ? 'Nhập nội dung để Hydrogen / Helium khảo sát...'
                  : 'Trao đổi với Codex...'
              }
              className="flex-1 max-h-[120px] min-h-[42px] rounded-[18px] bg-[#F1F5F9] border border-[#E2E8F0] px-3.5 py-2.5 text-[14px] focus:outline-none focus:border-[#2563EB] resize-none"
            />
            {isBusy ? (
              <button
                type="button"
                aria-label="Dừng lượt đang chạy"
                onClick={() => {
                  const busySlot = store.state.slots.find((s) => s.is_busy || s.is_cancelling)?.slot_id || 'codex';
                  void store.dispatchCommand(`cancel_${busySlot}`, 'cancel_slot_turn', { slot_id: busySlot });
                }}
                className="w-11 h-11 rounded-full bg-[#DC2626] text-white flex items-center justify-center shrink-0"
              >
                <Square className="w-4 h-4 fill-white" />
              </button>
            ) : (
              <button
                type="button"
                aria-label="Gửi tin nhắn"
                disabled={!draft.trim() || !store.endpoint}
                onClick={sendMessage}
                className={`w-11 h-11 rounded-full flex items-center justify-center shrink-0 text-white ${
                  draft.trim() && store.endpoint ? 'bg-[#2563EB]' : 'bg-[#94A3B8]'
                }`}
              >
                <ArrowUp className="w-5 h-5" />
              </button>
            )}
          </div>
        </div>
      )}

      <BottomSheet
        open={Boolean(activePlan)}
        title={activePlan?.plan.title || 'Chi tiết kế hoạch'}
        subtitle={activePlan?.plan.created_at_full_label || activePlan?.plan.plan_uid}
        onClose={() => setActivePlan(null)}
      >
        {activePlan && (
          <div className="flex flex-col gap-3">
            {!activePlan.plan.is_valid && activePlan.plan.validation_warning && (
              <div className="p-3 rounded-xl bg-[#FEF3C7] border border-[#FDE68A] text-[12.5px] text-[#92400E] font-medium">
                {activePlan.plan.validation_warning}
              </div>
            )}
            <BridgeCard>
              <div className="text-[12.5px] font-bold text-[#0F172A]">Mục tiêu</div>
              <div className="text-[13px] text-[#334155] leading-relaxed">{activePlan.plan.objective}</div>
              <div className="flex flex-wrap gap-1.5">
                <StatusPill text={`Thực thi: ${activePlan.plan.executor_slot}`} tone="amber" showDot={false} />
                <StatusPill text={`Kiểm chứng: ${activePlan.plan.verifier_slot}`} tone="green" showDot={false} />
              </div>
            </BridgeCard>
            <BridgeCard>
              <div className="text-[12.5px] font-bold text-[#0F172A]">
                Các bước thực hiện ({activePlan.plan.steps_summary.length})
              </div>
              {activePlan.plan.steps_summary.map((st, idx) => (
                <div key={idx} className="text-[12.5px] text-[#334155] p-2 rounded-lg bg-[#F8FAFC] border border-[#E2E8F0]">
                  <b>{idx + 1}.</b> {st}
                </div>
              ))}
            </BridgeCard>
            <BridgeCard>
              <div className="text-[12.5px] font-bold text-[#0F172A]">
                Tệp mục tiêu ({activePlan.plan.target_paths.length})
              </div>
              <div className="flex flex-col gap-1">
                {activePlan.plan.target_paths.length === 0 ? (
                  <div className="text-[12px] text-[#DC2626] font-semibold">
                    ⚠️ Kế hoạch thiếu target_paths — cần bổ sung trước khi tạo quy trình!
                  </div>
                ) : (
                  activePlan.plan.target_paths.map((p) => (
                    <div key={p} className="text-[11.5px] font-mono text-[#2563EB] break-all">
                      • {p}
                    </div>
                  ))
                )}
              </div>
            </BridgeCard>
            {activePlan.plan.linked_task_id ? (
              <BusyButton
                title={`Mở quy trình ${activePlan.plan.linked_task_id}`}
                variant="emerald"
                fullWidth
                onClick={() => {
                  const tid = activePlan.plan.linked_task_id;
                  setActivePlan(null);
                  store.navigateToWorkflowStep(tid);
                }}
              />
            ) : (
              <div className="flex flex-col gap-2">
                <BusyButton
                  title="Duyệt & Bắt đầu ngay"
                  variant="primary"
                  isBusy={store.isActionBusy(`apr_plan_${activePlan.plan.plan_uid}`)}
                  disabled={!store.isConnectedToPc || !activePlan.plan.is_valid}
                  fullWidth
                  onClick={() => {
                    const p = activePlan.plan;
                    void store.dispatchCommand(
                      `apr_plan_${p.plan_uid}`,
                      'approve_plan',
                      {
                        plan_uid: p.plan_uid,
                        raw_plan_markdown: p.raw_plan_markdown,
                        message_body: activePlan.msg.body,
                        start_immediately: true,
                      },
                      {
                        onResponse: (resp) => {
                          setActivePlan(null);
                          const tid = typeof resp.data?.task_id === 'string' ? resp.data.task_id : '';
                          if (tid) store.navigateToWorkflowStep(tid);
                        },
                      },
                    );
                  }}
                />
                <BusyButton
                  title="Chỉ tạo sơ đồ (chưa chạy)"
                  variant="outline"
                  isBusy={store.isActionBusy(`apr_plan_${activePlan.plan.plan_uid}`)}
                  disabled={!store.isConnectedToPc || !activePlan.plan.is_valid}
                  fullWidth
                  onClick={() => {
                    const p = activePlan.plan;
                    void store.dispatchCommand(
                      `apr_plan_${p.plan_uid}`,
                      'approve_plan',
                      {
                        plan_uid: p.plan_uid,
                        raw_plan_markdown: p.raw_plan_markdown,
                        message_body: activePlan.msg.body,
                        start_immediately: false,
                      },
                      {
                        onResponse: (resp) => {
                          setActivePlan(null);
                          const tid = typeof resp.data?.task_id === 'string' ? resp.data.task_id : '';
                          if (tid) store.navigateToWorkflowStep(tid);
                        },
                      },
                    );
                  }}
                />
              </div>
            )}
          </div>
        )}
      </BottomSheet>
    </div>
  );
};

const MessageBubble: React.FC<{
  msg: MobileChatMessageDto;
  isGroup: boolean;
  isOlder: boolean;
  onOpenPlan: (plan: MobilePlanCardDto, msg: MobileChatMessageDto) => void;
}> = ({ msg, isGroup, isOlder, onOpenPlan }) => {
  const store = useBridgeStore();
  const [showVi, setShowVi] = useState(false);
  const [userExpanded, setUserExpanded] = useState<boolean | null>(null);

  const fullEntry = store.expandedMessages[msg.message_uid];
  const isServerTruncated = Boolean(msg.body_truncated) && !fullEntry;
  const loadingFull = Boolean(store.loadingMessageUids[msg.message_uid]);
  const sizeBadge = msg.full_body_bytes
    ? `${Math.max(1, Math.round(msg.full_body_bytes / 1024))} KB`
    : 'đầy đủ';

  if (msg.sender_kind.toLowerCase() === 'you') {
    const fullYouText = fullEntry?.body || msg.body;
    const isLongYou =
      Boolean(msg.body_truncated) ||
      Boolean(fullEntry) ||
      fullYouText.length > 550 ||
      fullYouText.split('\n').length > 12;
    const defaultYouExpanded = !(isServerTruncated || (isOlder && isLongYou));
    const youExpanded =
      isServerTruncated ? false : userExpanded !== null ? userExpanded : defaultYouExpanded;

    return (
      <div className="shrink-0 flex flex-col items-end gap-1 pl-10">
        <div className="bg-[#2563EB] text-white rounded-[16px] px-3.5 py-2.5 text-[14px] whitespace-pre-wrap break-words leading-snug max-w-full">
          <div className={!youExpanded ? 'relative shrink-0 max-h-[180px] overflow-hidden' : ''}>
            {fullYouText}
            {!youExpanded && (
              <div className="pointer-events-none absolute inset-x-0 bottom-0 h-10 bg-gradient-to-t from-[#2563EB] via-[#2563EB]/80 to-transparent" />
            )}
          </div>
          {isLongYou && (
            <button
              type="button"
              disabled={loadingFull}
              onClick={() => {
                if (isServerTruncated) {
                  setUserExpanded(true);
                  store.fetchFullMessage(msg.slot_id, msg.message_uid, msg.id);
                } else {
                  setUserExpanded(!youExpanded);
                }
              }}
              className="mt-1.5 inline-flex items-center gap-1 text-[11.5px] font-bold text-[#DBEAFE] underline-offset-2 hover:underline"
            >
              {loadingFull && <Loader2 className="w-3 h-3 animate-spin" />}
              {youExpanded
                ? 'Thu gọn ▴'
                : isServerTruncated
                ? `Xem đầy đủ (${sizeBadge}) ▾`
                : 'Xem đầy đủ ▾'}
            </button>
          )}
        </div>
        <div className="text-[10.5px] text-[#64748B]">Bạn · {msg.sent_time_label || ''}</div>
      </div>
    );
  }

  const isError = msg.sender_kind.toLowerCase() === 'error';
  const idMeta = slotIdentity(msg.slot_id, msg.author);
  const accent = isError ? '#DC2626' : idMeta.fg;
  const rawBody = fullEntry?.body || msg.body;
  const viBody = fullEntry?.translatedVi || msg.translated_vi;
  const display = showVi && viBody ? viBody : rawBody;
  const isLongAgent =
    Boolean(msg.body_truncated) ||
    Boolean(fullEntry) ||
    display.length > 900 ||
    display.split('\n').length > 18;
  const defaultAgentExpanded =
    msg.streaming || !(isServerTruncated || (isOlder && isLongAgent));
  const agentExpanded = msg.streaming
    ? true
    : isServerTruncated
    ? false
    : userExpanded !== null
    ? userExpanded
    : defaultAgentExpanded;

  return (
    <div
      data-testid="agent-message-card"
      className="shrink-0 flex rounded-[14px] border"
      style={{
        backgroundColor: isError ? '#FEF2F2' : '#FFFFFF',
        borderColor: isError ? '#FECACA' : '#E2E8F0',
      }}
    >
      <div className="w-[3.5px] shrink-0 rounded-l-[13px]" style={{ backgroundColor: accent }} />
      <div className="flex-1 min-w-0 p-3 flex flex-col gap-2">
        <div className="flex items-center gap-2 min-w-0">
          <div
            className="w-7 h-7 rounded-full flex items-center justify-center shrink-0"
            style={{ backgroundColor: isError ? '#FEE2E2' : idMeta.bg }}
          >
            <SlotIcon slotId={msg.slot_id} size={13} color={accent} />
          </div>
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-1 min-w-0">
              <span className="text-[13px] font-bold text-[#0F172A] shrink-0">{idMeta.shortName}</span>
              <span className="text-[11px] font-semibold shrink-0" style={{ color: accent }}>
                · Slot {idMeta.slotNumber}
              </span>
              {isGroup && (
                <span className="text-[11px] text-[#64748B] truncate">· {idMeta.roleLabel}</span>
              )}
            </div>
            <div className="flex items-center gap-2 text-[10.5px] text-[#64748B]">
              <span>{msg.sent_time_label || 'Không rõ giờ'}</span>
              {msg.streaming && <span className="text-[#2563EB] font-semibold">Đang trả lời...</span>}
            </div>
          </div>
        </div>

        {msg.flowcard_task_id && (
          <button
            type="button"
            onClick={() => store.navigateToWorkflowStep(msg.flowcard_task_id!)}
            className="self-start inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-[#F1F5F9] border border-[#E2E8F0] text-[11px] font-semibold text-[#2563EB]"
          >
            <GitBranch className="w-3 h-3" />
            {msg.flowcard_code || msg.flowcard_task_id}
            {msg.flowcard_turn_label ? ` · ${msg.flowcard_turn_label}` : ''}
          </button>
        )}

        <div className={!agentExpanded ? 'relative shrink-0 max-h-[240px] overflow-hidden' : 'shrink-0'}>
          <MarkdownView content={display} onCopy={(t) => store.copyText(t)} />
          {!agentExpanded && (
            <div
              className={`pointer-events-none absolute inset-x-0 bottom-0 h-14 bg-gradient-to-t ${
                isError
                  ? 'from-[#FEF2F2] via-[#FEF2F2]/85 to-transparent'
                  : 'from-white via-white/85 to-transparent'
              }`}
            />
          )}
        </div>

        {!agentExpanded && (isServerTruncated || isLongAgent) && (
          <button
            type="button"
            disabled={loadingFull}
            onClick={() => {
              setUserExpanded(true);
              if (isServerTruncated) {
                store.fetchFullMessage(msg.slot_id, msg.message_uid, msg.id);
              }
            }}
            className="w-full py-2 rounded-xl border border-[#BFDBFE] bg-[#EFF6FF] text-[#2563EB] text-[12.5px] font-bold inline-flex items-center justify-center gap-1.5"
          >
            {loadingFull && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
            {isServerTruncated
              ? `Xem đầy đủ nội dung (${sizeBadge}) ▾`
              : 'Xem đầy đủ nội dung ▾'}
          </button>
        )}

        {agentExpanded && isLongAgent && !msg.streaming && (
          <button
            type="button"
            onClick={() => setUserExpanded(false)}
            className="self-start px-3 py-1 rounded-full border border-[#E2E8F0] bg-[#F8FAFC] text-[#475569] text-[11.5px] font-bold"
          >
            Thu gọn nội dung ▴
          </button>
        )}

        {msg.plan_card && (
          <button
            type="button"
            onClick={() => onOpenPlan(msg.plan_card!, msg)}
            className="w-full text-left p-3 rounded-xl border flex flex-col gap-1.5"
            style={{
              backgroundColor: msg.plan_card.linked_task_id ? '#F0FDF4' : '#FEF3C7',
              borderColor: msg.plan_card.linked_task_id ? '#BBF7D0' : '#FDE68A',
            }}
          >
            <div className="flex items-center justify-between gap-2">
              <span className="text-[12.5px] font-bold text-[#0F172A] truncate">
                {msg.plan_card.title}
              </span>
              <StatusPill
                text={msg.plan_card.linked_task_id ? `Đã duyệt · ${msg.plan_card.linked_task_id}` : 'Chờ duyệt'}
                tone={msg.plan_card.linked_task_id ? 'green' : 'amber'}
                showDot={false}
              />
            </div>
            <div className="text-[11.5px] text-[#475569] line-clamp-2">{msg.plan_card.objective}</div>
            <div className="text-[11.5px] font-bold text-[#2563EB]">
              {msg.plan_card.linked_task_id ? 'Mở quy trình ›' : 'Xem chi tiết & Duyệt bắt đầu ›'}
            </div>
          </button>
        )}

        <div className="flex items-center gap-3 pt-0.5 text-[11.5px] font-semibold text-[#475569]">
          <button
            type="button"
            onClick={() => store.copyText(display)}
            className="inline-flex items-center gap-1 active:text-[#2563EB]"
          >
            <Copy className="w-3.5 h-3.5" />
            Chép
          </button>
          <button
            type="button"
            onClick={() => {
              if (viBody) {
                setShowVi((v) => !v);
              } else {
                setShowVi(true);
                void store.dispatchCommand(`tr_${msg.message_uid}`, 'translate_text', {
                  source_key: msg.translation_key,
                  message_uid: msg.message_uid,
                  slot_id: msg.slot_id,
                  message_id: msg.id,
                  text: rawBody,
                });
              }
            }}
            className="inline-flex items-center gap-1 text-[#2563EB]"
          >
            <Globe className="w-3.5 h-3.5" />
            {msg.is_translating ? 'Đang dịch...' : viBody && showVi ? 'Bản gốc' : 'Dịch tiếng Việt'}
          </button>
        </div>
        {msg.translation_error && !viBody && (
          <div className="text-[11px] text-[#DC2626]">⚠️ Lỗi dịch TV: {msg.translation_error}</div>
        )}
      </div>
    </div>
  );
};
