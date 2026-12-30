import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  ArrowDown,
  ArrowUp,
  ArrowUpRight,
  Check,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Copy,
  FileCode2,
  FileText,
  FlaskConical,
  GitBranch,
  Globe,
  ImagePlus,
  Lightbulb,
  Loader2,
  Lock,
  QrCode,
  Search,
  Sparkles,
  Square,
  X,
} from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { slotIdentity, toneColors } from '../core/theme';
import type {
  MobileChatImageDto,
  MobileChatMessageDto,
  MobilePlanCardDto,
  MobileSlotDto,
} from '../core/types';

const MAX_CHAT_IMAGES = 10;
const MAX_CHAT_IMAGE_BYTES = 8 * 1024 * 1024;

interface StagedChatImage {
  localId: string;
  fileName: string;
  previewUrl: string;
  uploading: boolean;
  uploaded?: MobileChatImageDto;
  error?: string;
}

async function prepareChatImageBlob(
  file: File,
): Promise<{ blob: Blob; fileName: string; mimeType: string; previewUrl: string }> {
  const mime = (file.type || 'image/jpeg').toLowerCase();
  const safeName = file.name || 'image.jpg';
  const makePreview = (b: Blob) => {
    try {
      return URL.createObjectURL(b);
    } catch {
      return '';
    }
  };
  // V4.0 §15.1: Preserve exact original image bytes when <= 8 MB so evidence isn't silently degraded!
  if (
    file.size <= MAX_CHAT_IMAGE_BYTES ||
    mime === 'image/gif' ||
    typeof document === 'undefined' ||
    typeof Image === 'undefined'
  ) {
    if (file.size > MAX_CHAT_IMAGE_BYTES) {
      throw new Error('Ảnh vượt quá dung lượng tối đa 8 MB.');
    }
    return { blob: file, fileName: safeName, mimeType: mime, previewUrl: makePreview(file) };
  }
  try {
    const srcUrl = makePreview(file);
    if (!srcUrl) {
      return { blob: file, fileName: safeName, mimeType: mime, previewUrl: '' };
    }
    const img = await new Promise<HTMLImageElement>((resolve, reject) => {
      const el = new Image();
      el.onload = () => resolve(el);
      el.onerror = () => reject(new Error('decode'));
      el.src = srcUrl;
    });
    const maxEdge = 1600;
    let w = img.naturalWidth || img.width;
    let h = img.naturalHeight || img.height;
    if (w <= maxEdge && h <= maxEdge && file.size <= 600 * 1024) {
      return { blob: file, fileName: safeName, mimeType: mime, previewUrl: srcUrl };
    }
    const scale = Math.min(1, maxEdge / Math.max(w, h, 1));
    w = Math.max(1, Math.round(w * scale));
    h = Math.max(1, Math.round(h * scale));
    const canvas = document.createElement('canvas');
    canvas.width = w;
    canvas.height = h;
    const ctx = canvas.getContext('2d');
    if (!ctx) {
      return { blob: file, fileName: safeName, mimeType: mime, previewUrl: srcUrl };
    }
    ctx.drawImage(img, 0, 0, w, h);
    const outBlob = await new Promise<Blob | null>((resolve) =>
      canvas.toBlob(resolve, 'image/jpeg', 0.84),
    );
    if (!outBlob) {
      return { blob: file, fileName: safeName, mimeType: mime, previewUrl: srcUrl };
    }
    if (outBlob.size > MAX_CHAT_IMAGE_BYTES) {
      try {
        URL.revokeObjectURL(srcUrl);
      } catch {
        // ignore
      }
      throw new Error('Ảnh vượt quá dung lượng tối đa 8 MB sau khi nén.');
    }
    try {
      URL.revokeObjectURL(srcUrl);
    } catch {
      // ignore
    }
    const jpgName = safeName.replace(/\.[a-z0-9]+$/i, '') + '.jpg';
    return {
      blob: outBlob,
      fileName: jpgName,
      mimeType: 'image/jpeg',
      previewUrl: makePreview(outBlob),
    };
  } catch (err) {
    if (err instanceof Error && err.message.includes('8 MB')) throw err;
    if (file.size > MAX_CHAT_IMAGE_BYTES) {
      throw new Error('Ảnh vượt quá dung lượng tối đa 8 MB.');
    }
    return { blob: file, fileName: safeName, mimeType: mime, previewUrl: makePreview(file) };
  }
}
import { AppRootHeaderBar } from '../components/HeaderBar';
import { MarkdownView } from '../components/MarkdownView';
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

export const InteractionView: React.FC = () => {
  const store = useBridgeStore();
  const [search, setSearch] = useState('');
  const isCarbonCoord = (store.state.settings.coordinator_agent ?? 'codex').toLowerCase() === 'carbon';
  const coordName = isCarbonCoord ? 'Carbon' : 'Codex';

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
    <div className="flex flex-col h-full w-full max-w-full overflow-x-hidden bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3.5 min-w-0">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-[22px] font-bold text-[#0F172A] leading-tight">Tương tác</h1>
            <p className="text-[12.5px] text-[#475569]">Trao đổi nhóm và xem lịch sử từng Agent</p>
          </div>
          {pendingPlans > 0 && <StatusPill text={`${pendingPlans} kế hoạch chờ`} tone="amber" />}
        </div>

        <SearchInputBar
          value={search}
          onChange={setSearch}
          placeholder="Tìm kênh, agent hoặc nội dung tin nhắn..."
        />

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
              title={`Kênh Chung — ${coordName}`}
              subtitle={`Nhóm phối hợp 8 Agent · Điều phối chính: ${coordName}`}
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
  const preview = lastMsg
    ? (lastMsg.report_summary_headline || lastMsg.body.replace(/\s+/g, ' ')).slice(0, 140)
    : 'Chưa có tin nhắn trong phiên hiện tại.';
  void isGroup;

  return (
    <button
      type="button"
      onClick={onClick}
      className="tap-scale shrink-0 w-full text-left bg-white border border-[#E2E8F0] rounded-[16px] p-3 flex items-start gap-3 active:bg-[#F8FAFC]"
    >
      <div className="relative shrink-0">
        <SlotIcon slotId={channelId} size="md" />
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
  const isCarbonCoord = (store.state.settings.coordinator_agent ?? 'codex').toLowerCase() === 'carbon';
  const coordSlotId = isCarbonCoord ? 'carbon' : 'codex';
  const coordName = isCarbonCoord ? 'Carbon' : 'Codex';
  const codexQuotaZero =
    Boolean(store.state.settings.codex_quota_exhausted) ||
    (store.state.quotas.codex_5h_pct === 0 && store.state.quotas.codex_summary.trim().length > 0) ||
    (store.state.quotas.codex_wk_pct === 0 && store.state.quotas.codex_summary.trim().length > 0);
  const currentSlot = isGroup
    ? store.state.slots.find((s) => s.slot_id === coordSlotId)
    : store.state.slots.find((s) => s.slot_id.toLowerCase() === channelId.toLowerCase());
  const identity = slotIdentity(channelId, currentSlot?.display_name, currentSlot?.role_label);
  const messages = isGroup ? store.state.group_messages : currentSlot?.messages ?? [];
  const lastUnansweredUserText = useMemo(() => {
    if (!isGroup || messages.length === 0) return '';
    const last = messages[messages.length - 1];
    if (last.sender_kind !== 'you' && last.sender_kind !== 'error') return '';
    for (let i = messages.length - 1; i >= 0; i--) {
      if (messages[i].sender_kind === 'you' && (messages[i].body || '').trim()) {
        return (messages[i].body || '').trim();
      }
      if (messages[i].sender_kind === 'agent') return '';
    }
    return '';
  }, [isGroup, messages]);
  const switchCoordinator = (agent: 'codex' | 'carbon', resendText?: string) => {
    void store.dispatchCommand(
      `set_coord_${agent}`,
      'update_app_setting',
      { key: 'coordinator_agent', value: agent },
      resendText
        ? {
            onResponse: () => {
              void store.dispatchCommand('send_msg_coord_retry', 'send_message', {
                target: 'group',
                text: resendText,
                ask_plan: store.chatMode === 'plan',
                chat_mode: store.chatMode,
                survey_target: store.surveyTarget,
              });
            },
          }
        : undefined,
    );
  };
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const composerRef = useRef<HTMLTextAreaElement | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const [atBottom, setAtBottom] = useState(true);
  const [activePlan, setActivePlan] = useState<{ plan: MobilePlanCardDto; msg: MobileChatMessageDto } | null>(null);
  const [showRawPlanMd, setShowRawPlanMd] = useState(false);
  const [stagedImages, setStagedImages] = useState<StagedChatImage[]>([]);

  const revokePreview = (url: string) => {
    if (!url) return;
    try {
      URL.revokeObjectURL(url);
    } catch {
      // ignore
    }
  };

  const handleFilesSelected = async (files: File[]) => {
    if (!files.length) return;
    const imageFiles = files.filter(
      (f) => !f.type || f.type.startsWith('image/'),
    );
    if (!imageFiles.length) return;
    const remaining = Math.max(0, MAX_CHAT_IMAGES - stagedImages.length);
    if (remaining === 0) {
      store.showToast('Tối đa 10 ảnh cho mỗi tin nhắn.', 'amber');
      return;
    }
    if (imageFiles.length > remaining) {
      store.showToast('Tối đa 10 ảnh cho mỗi tin nhắn (chỉ thêm phần còn trống).', 'amber');
    }
    const batch = imageFiles.slice(0, remaining);
    for (const file of batch) {
      const localId = `loc_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
      let prepared: { blob: Blob; fileName: string; mimeType: string; previewUrl: string };
      try {
        prepared = await prepareChatImageBlob(file);
      } catch (err) {
        store.showToast(err instanceof Error ? err.message : 'Ảnh không hợp lệ.', 'red');
        continue;
      }
      setStagedImages((prev) => [
        ...prev,
        {
          localId,
          fileName: prepared.fileName,
          previewUrl: prepared.previewUrl,
          uploading: true,
        },
      ]);
      try {
        const uploaded = await store.uploadChatImage(
          prepared.blob,
          prepared.fileName,
          prepared.mimeType,
        );
        setStagedImages((prev) =>
          prev.map((item) =>
            item.localId === localId
              ? { ...item, uploading: false, uploaded, error: undefined }
              : item,
          ),
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Tải ảnh thất bại.';
        setStagedImages((prev) =>
          prev.map((item) =>
            item.localId === localId ? { ...item, uploading: false, error: msg } : item,
          ),
        );
        store.showToast(msg, 'red');
      }
    }
  };

  const removeStagedImage = (localId: string) => {
    setStagedImages((prev) => {
      const hit = prev.find((x) => x.localId === localId);
      if (hit) revokePreview(hit.previewUrl);
      return prev.filter((x) => x.localId !== localId);
    });
  };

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

  useEffect(() => {
    const el = composerRef.current;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.min(120, Math.max(40, el.scrollHeight))}px`;
  }, [draft]);

  const readyImages = stagedImages.filter((x) => Boolean(x.uploaded) && !x.uploading && !x.error);
  const anyUploading = stagedImages.some((x) => x.uploading);
  const canSend = (draft.trim().length > 0 || readyImages.length > 0) && !anyUploading && Boolean(store.endpoint);

  const sendMessage = () => {
    const text = draft.trim();
    const imageIds = readyImages.map((x) => x.uploaded!.image_id);
    if ((!text && imageIds.length === 0) || anyUploading || !store.endpoint) return;
    store.setDraft(channelId, '');
    stagedImages.forEach((x) => revokePreview(x.previewUrl));
    setStagedImages([]);
    if (composerRef.current) composerRef.current.style.height = '40px';
    setAtBottom(true);
    void store.dispatchCommand('send_msg_codex', 'send_message', {
      target: 'group',
      text,
      ask_plan: store.chatMode === 'plan',
      chat_mode: store.chatMode,
      survey_target: store.surveyTarget,
      ...(imageIds.length > 0 ? { image_ids: imageIds } : {}),
    });
  };

  return (
    <div className="flex flex-col h-full w-full max-w-full overflow-x-hidden bg-[#F7F8FA]">
      <div className="sticky top-0 z-20 bg-white border-b border-[#E2E8F0] safe-pt shrink-0">
        <div className="h-[52px] px-2 flex items-center gap-1.5 min-w-0">
          <button
            type="button"
            onClick={onBack}
            className="inline-flex items-center gap-0.5 px-1 h-10 text-[#2563EB] font-semibold text-[14px] shrink-0"
          >
            <ChevronLeft className="w-5 h-5" />
            <span>Quay lại</span>
          </button>
          <div className="min-w-0 flex-1 flex items-center gap-2">
            {!isGroup && <SlotIcon slotId={channelId} size="sm" />}
            <div className="min-w-0 flex-1">
              <div className="text-[14px] font-bold text-[#0F172A] truncate leading-tight">
                {isGroup ? `Kênh Chung — ${coordName}` : `${identity.shortName} · Slot ${identity.slotNumber}`}
              </div>
              <div className="text-[10.5px] text-[#475569] truncate">
                {isGroup ? 'Nhóm phối hợp 8 Agent' : identity.roleLabel}
              </div>
            </div>
          </div>
          {isGroup ? (
            <button
              type="button"
              data-testid="header-coord-switch"
              onClick={() => switchCoordinator(isCarbonCoord ? 'codex' : 'carbon')}
              className={`inline-flex items-center gap-1 px-2.5 py-1.5 rounded-full border text-[11px] font-bold whitespace-nowrap shrink-0 ${
                isCarbonCoord
                  ? 'bg-[#FFFBEB] text-[#B45309] border-[#F59E0B]'
                  : 'bg-[#EFF6FF] text-[#2563EB] border-[#BFDBFE]'
              }`}
              title="Đổi Agent điều phối chính (Codex ⇄ Carbon)"
            >
              <span>ĐP: {coordName}</span>
              <span className="text-[10px]">⇄</span>
            </button>
          ) : (
            activeWf && (
              <button
                type="button"
                onClick={() => store.navigateToWorkflowStep(activeWf.task_id)}
                className="inline-flex items-center gap-1 px-2 py-1.5 rounded-full bg-[#EFF6FF] border border-[#BFDBFE] text-[#2563EB] text-[10.5px] font-mono font-bold shrink-0 max-w-[120px] truncate"
              >
                <GitBranch className="w-3 h-3 shrink-0" />
                <span className="truncate">{activeWf.task_id}</span>
              </button>
            )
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
          className="h-full w-full max-w-full overflow-y-auto overflow-x-hidden scroll-ios p-3 flex flex-col gap-3 min-w-0"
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
              icon={<SlotIcon slotId={channelId} size="lg" />}
              title={isGroup ? 'Kênh Chung chưa có tin nhắn' : `${identity.shortName} chưa có lịch sử`}
              message={
                isGroup
                  ? 'Chọn chế độ Trao đổi, Khảo sát (Tự động / Hydrogen / Helium) hoặc Lập kế hoạch rồi gửi yêu cầu.'
                  : `Kênh này chỉ hiển thị lịch sử. Vui lòng gửi yêu cầu mới tại Kênh Chung — ${coordName}.`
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
            Kênh lịch sử chỉ đọc. Gửi yêu cầu tại Kênh chung — {coordName}.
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
        <div className="bg-white border-t border-[#E2E8F0] pt-2 px-3 pb-2.5 flex flex-col gap-2 safe-pb w-full max-w-full min-w-0">
          <div className="flex flex-wrap gap-1.5 w-full">
            {[
              { id: 'exchange' as const, label: 'Trao đổi' },
              { id: 'survey' as const, label: 'Khảo sát' },
              { id: 'quality_check' as const, label: 'Kiểm tra' },
              { id: 'plan' as const, label: 'Lập kế hoạch' },
              { id: 'adjust_plan' as const, label: 'Điều chỉnh' },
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
                className={`min-w-0 px-2.5 py-1.5 rounded-full text-[11px] font-bold border whitespace-nowrap truncate text-center ${
                  store.chatMode === m.id
                    ? 'bg-[#2563EB] text-white border-[#2563EB]'
                    : 'bg-[#F1F5F9] text-[#0F172A] border-[#E2E8F0]'
                }`}
              >
                {m.label}
              </button>
            ))}
          </div>

          {!isCarbonCoord && codexQuotaZero && (
            <div className="p-2.5 rounded-xl bg-[#FFFBEB] border border-[#F59E0B] flex flex-col gap-2">
              <div className="text-[11.5px] font-semibold text-[#92400E] leading-snug">
                ⚠ Codex đã hết hạn mức (quota/token). Chuyển sang <b>04 · Carbon</b> để tiếp quản kèm đầy đủ ngữ cảnh bàn giao?
              </div>
              <div className="flex flex-wrap gap-1.5">
                <button
                  type="button"
                  onClick={() => switchCoordinator('carbon')}
                  className="px-2.5 py-1.5 rounded-lg bg-[#D97706] text-white text-[11.5px] font-bold whitespace-nowrap"
                >
                  Chuyển sang Carbon
                </button>
                {lastUnansweredUserText && (
                  <button
                    type="button"
                    onClick={() => switchCoordinator('carbon', lastUnansweredUserText)}
                    className="px-2.5 py-1.5 rounded-lg bg-[#2563EB] text-white text-[11.5px] font-bold whitespace-nowrap"
                  >
                    Chuyển sang Carbon &amp; Gửi lại câu vừa rồi
                  </button>
                )}
              </div>
            </div>
          )}

          {store.chatMode === 'survey' && (
            <div className="flex items-center gap-1.5 w-full min-w-0">
              <span className="text-[11px] font-semibold text-[#475569] shrink-0">Bằng:</span>
              <div className="flex-1 min-w-0 grid grid-cols-3 gap-1">
                {[
                  { id: 'auto' as const, label: 'Tự động' },
                  { id: 'hydrogen' as const, label: 'Hydrogen' },
                  { id: 'helium' as const, label: 'Helium' },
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
                      className={`min-w-0 inline-flex items-center justify-center gap-1 px-1.5 py-1 rounded-full text-[11px] font-bold border whitespace-nowrap truncate ${
                        sel
                          ? 'bg-[#ECFEFF] text-[#0E7490] border-[#0891B2]'
                          : 'bg-[#F1F5F9] text-[#0F172A] border-[#E2E8F0]'
                      }`}
                    >
                      <span className="w-1.5 h-1.5 rounded-full shrink-0" style={{ backgroundColor: online ? '#16A34A' : '#94A3B8' }} />
                      <span className="truncate">{opt.label}</span>
                    </button>
                  );
                })}
              </div>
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

          {stagedImages.length > 0 && (
            <div data-testid="staged-image-strip" className="flex flex-col gap-1.5 w-full min-w-0">
              <div className="flex items-center justify-between text-[11px] font-semibold text-[#475569]">
                <span>Đính kèm {stagedImages.length}/{MAX_CHAT_IMAGES} ảnh</span>
                <button
                  type="button"
                  onClick={() => {
                    stagedImages.forEach((x) => revokePreview(x.previewUrl));
                    setStagedImages([]);
                  }}
                  className="text-[#DC2626] font-bold"
                >
                  Xóa hết
                </button>
              </div>
              <div className="flex items-center gap-2 overflow-x-auto no-scrollbar pb-0.5">
                {stagedImages.map((item) => (
                  <div
                    key={item.localId}
                    className="relative w-14 h-14 rounded-xl border border-[#CBD5E1] bg-[#F1F5F9] shrink-0 overflow-hidden"
                  >
                    {item.previewUrl ? (
                      <img
                        src={item.previewUrl}
                        alt={item.fileName}
                        className="w-full h-full object-contain bg-[#F8FAFC]"
                      />
                    ) : (
                      <div className="w-full h-full flex items-center justify-center text-[9px] text-[#475569] px-1 text-center break-all">
                        {item.fileName}
                      </div>
                    )}
                    {item.uploading && (
                      <div className="absolute inset-0 bg-black/40 flex items-center justify-center">
                        <Loader2 className="w-4 h-4 text-white animate-spin" />
                      </div>
                    )}
                    {item.error && (
                      <div className="absolute inset-0 bg-[#DC2626]/75 flex items-center justify-center text-[9px] font-bold text-white px-0.5 text-center">
                        Lỗi
                      </div>
                    )}
                    <button
                      type="button"
                      aria-label={`Xóa ${item.fileName}`}
                      onClick={() => removeStagedImage(item.localId)}
                      className="absolute top-0.5 right-0.5 w-4 h-4 rounded-full bg-black/70 text-white flex items-center justify-center"
                    >
                      <X className="w-2.5 h-2.5" />
                    </button>
                  </div>
                ))}
              </div>
            </div>
          )}

          <div className="flex items-end gap-2 w-full min-w-0">
            <input
              ref={fileInputRef}
              data-testid="chat-image-input"
              type="file"
              accept="image/*"
              multiple
              className="hidden"
              onChange={(e) => {
                const list = Array.from(e.target.files ?? []);
                e.target.value = '';
                void handleFilesSelected(list);
              }}
            />
            <button
              type="button"
              data-testid="chat-attach-image-btn"
              aria-label="Đính kèm ảnh (tối đa 10)"
              disabled={!store.endpoint || stagedImages.length >= MAX_CHAT_IMAGES}
              onClick={() => fileInputRef.current?.click()}
              className={`relative w-10 h-10 rounded-full flex items-center justify-center shrink-0 border ${
                stagedImages.length > 0
                  ? 'bg-[#EFF6FF] border-[#BFDBFE] text-[#2563EB]'
                  : 'bg-[#F1F5F9] border-[#E2E8F0] text-[#475569]'
              } ${!store.endpoint || stagedImages.length >= MAX_CHAT_IMAGES ? 'opacity-50' : ''}`}
            >
              <ImagePlus className="w-4.5 h-4.5" />
              {stagedImages.length > 0 && (
                <span className="absolute -top-1 -right-1 min-w-[16px] h-[16px] px-1 rounded-full bg-[#2563EB] text-white text-[9.5px] font-bold flex items-center justify-center">
                  {stagedImages.length}
                </span>
              )}
            </button>
            <textarea
              ref={composerRef}
              value={draft}
              onChange={(e) => store.setDraft(channelId, e.target.value)}
              onDragOver={(e) => {
                if (e.dataTransfer?.types?.includes('Files')) {
                  e.preventDefault();
                }
              }}
              onDrop={(e) => {
                const dropped = Array.from(e.dataTransfer?.files ?? []).filter((f) =>
                  f.type.startsWith('image/'),
                );
                if (dropped.length > 0) {
                  e.preventDefault();
                  void handleFilesSelected(dropped);
                }
              }}
              onPaste={(e) => {
                const files: File[] = [];
                for (const item of Array.from(e.clipboardData?.items ?? [])) {
                  if (item.kind === 'file' && item.type.startsWith('image/')) {
                    const f = item.getAsFile();
                    if (f) files.push(f);
                  }
                }
                if (files.length > 0) {
                  void handleFilesSelected(files);
                }
              }}
              rows={1}
              placeholder={
                store.chatMode === 'plan'
                  ? `Mô tả mục tiêu để ${coordName} lập kế hoạch...`
                  : store.chatMode === 'survey'
                  ? 'Nhập nội dung để Helium / Hydrogen khảo sát...'
                  : store.chatMode === 'quality_check'
                  ? 'Mô tả phạm vi cần Carbon + Sol kiểm tra chất lượng / bảo mật (chỉ đọc)...'
                  : store.chatMode === 'adjust_plan'
                  ? 'Mô tả điều chỉnh cho quy trình hiện tại (giữ nguyên các bước đã đạt)...'
                  : `Trao đổi với ${coordName}...`
              }
              className="flex-1 min-w-0 max-h-[120px] min-h-[40px] rounded-[20px] bg-[#F1F5F9] border border-[#E2E8F0] px-3.5 py-2.5 text-[14px] leading-snug focus:outline-none focus:border-[#2563EB] resize-none"
            />
            {isBusy ? (
              <button
                type="button"
                aria-label="Dừng lượt đang chạy"
                onClick={() => {
                  const busySlot = store.state.slots.find((s) => s.is_busy || s.is_cancelling)?.slot_id || coordSlotId;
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
                disabled={!canSend}
                onClick={sendMessage}
                className={`w-11 h-11 rounded-full flex items-center justify-center shrink-0 text-white ${
                  canSend ? 'bg-[#2563EB]' : 'bg-[#94A3B8]'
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
        title={activePlan?.plan.display_title || activePlan?.plan.title || 'Chi tiết kế hoạch'}
        subtitle={activePlan?.plan.created_at_full_label || activePlan?.plan.plan_uid}
        onClose={() => {
          setActivePlan(null);
          setShowRawPlanMd(false);
        }}
        footer={
          activePlan ? (
            activePlan.plan.linked_task_id ? (
              <BusyButton
                title={`Mở quy trình ${activePlan.plan.linked_task_id}`}
                variant="emerald"
                fullWidth
                onClick={() => {
                  const tid = activePlan.plan.linked_task_id;
                  setActivePlan(null);
                  setShowRawPlanMd(false);
                  store.navigateToWorkflowStep(tid);
                }}
              />
            ) : (
              <div className="flex flex-col gap-2">
                <BusyButton
                  title="Phê duyệt & Bắt đầu quy trình"
                  icon={<Check className="w-4 h-4" />}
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
                        message_uid: activePlan.msg.message_uid,
                        raw_plan_markdown: p.raw_plan_markdown,
                        message_body: activePlan.msg.body,
                        start_immediately: true,
                      },
                      {
                        onResponse: (resp) => {
                          setActivePlan(null);
                          setShowRawPlanMd(false);
                          const tid = typeof resp.data?.task_id === 'string' ? resp.data.task_id : '';
                          if (tid) store.navigateToWorkflowStep(tid);
                        },
                      },
                    );
                  }}
                />
                <BusyButton
                  title="Chỉ tạo quy trình (chờ bấm chạy sau)"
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
                        message_uid: activePlan.msg.message_uid,
                        raw_plan_markdown: p.raw_plan_markdown,
                        message_body: activePlan.msg.body,
                        start_immediately: false,
                      },
                      {
                        onResponse: (resp) => {
                          setActivePlan(null);
                          setShowRawPlanMd(false);
                          const tid = typeof resp.data?.task_id === 'string' ? resp.data.task_id : '';
                          if (tid) store.navigateToWorkflowStep(tid);
                        },
                      },
                    );
                  }}
                />
              </div>
            )
          ) : undefined
        }
      >
        {activePlan && (
          <div className="flex flex-col gap-3">
            {!activePlan.plan.is_valid && activePlan.plan.validation_warning && (
              <div className="p-3 rounded-xl bg-[#FEF3C7] border border-[#FDE68A] text-[12.5px] text-[#92400E] font-medium">
                {activePlan.plan.validation_warning}
              </div>
            )}
            <BridgeCard>
              <div className="flex items-center justify-between gap-2 flex-wrap">
                <StatusPill
                  text={activePlan.plan.linked_task_id ? `Đã tạo · ${activePlan.plan.linked_task_id}` : 'Chờ phê duyệt'}
                  tone={activePlan.plan.linked_task_id ? 'green' : 'amber'}
                />
                {(activePlan.plan.complexity || activePlan.plan.risk_level) && (
                  <StatusPill
                    text={[activePlan.plan.complexity, activePlan.plan.risk_level].filter(Boolean).join(' · ')}
                    tone="gray"
                    showDot={false}
                  />
                )}
              </div>
              <div className="text-[12.5px] font-bold text-[#0F172A]">Mục tiêu</div>
              <div className="text-[13px] text-[#334155] leading-relaxed">{activePlan.plan.objective}</div>
              <div className="flex flex-wrap items-center gap-1.5 pt-1 border-t border-[#F1F5F9]">
                <SlotIdentityChip slotId={activePlan.plan.executor_slot || 'neon'} label={`Thực thi: ${activePlan.plan.executor_slot}`} compact />
                <SlotIdentityChip slotId={activePlan.plan.verifier_slot || 'carbon'} label={`Kiểm chứng: ${activePlan.plan.verifier_slot}`} compact />
              </div>
            </BridgeCard>

            <BridgeCard>
              <div className="text-[12.5px] font-bold text-[#0F172A]">
                Lộ trình các bước ({activePlan.plan.steps_summary.length})
              </div>
              <div className="flex flex-col gap-2">
                {activePlan.plan.steps_summary.map((st, idx) => (
                  <div
                    key={idx}
                    className="flex items-start gap-2.5 p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0]"
                  >
                    <span className="w-6 h-6 rounded-full bg-[#2563EB] text-white text-[11.5px] font-bold flex items-center justify-center shrink-0 mt-0.5">
                      {idx + 1}
                    </span>
                    <span className="text-[12.5px] text-[#0F172A] leading-snug flex-1">{st}</span>
                  </div>
                ))}
              </div>
            </BridgeCard>

            <BridgeCard>
              <div className="text-[12.5px] font-bold text-[#0F172A]">
                Phạm vi tệp mục tiêu ({activePlan.plan.target_paths.length})
              </div>
              <div className="flex flex-col gap-1.5">
                {activePlan.plan.target_paths.length === 0 ? (
                  <div className="p-2.5 rounded-lg bg-[#FEF2F2] border border-[#FECACA] text-[12px] text-[#DC2626] font-semibold">
                    ⚠️ Kế hoạch thiếu target_paths — cần bổ sung trước khi tạo quy trình!
                  </div>
                ) : (
                  activePlan.plan.target_paths.map((p) => (
                    <div
                      key={p}
                      className="flex items-center gap-2 px-2.5 py-2 rounded-lg bg-[#F1F5F9] text-[11.5px] font-mono text-[#0F172A] break-all"
                    >
                      <FileCode2 className="w-3.5 h-3.5 text-[#2563EB] shrink-0" />
                      <span className="min-w-0 flex-1">{p}</span>
                    </div>
                  ))
                )}
              </div>
            </BridgeCard>

            {(activePlan.plan.acceptance_mode || activePlan.plan.acceptance_scenario_vi) && (
              <BridgeCard
                bg={activePlan.plan.acceptance_mode === 'no_dev' ? '#F8FAFC' : '#F0FDF4'}
                border={activePlan.plan.acceptance_mode === 'no_dev' ? '#E2E8F0' : '#BBF7D0'}
              >
                <div className="flex items-center gap-2 text-[12.5px] font-bold text-[#0F172A]">
                  <FlaskConical
                    className={`w-4 h-4 shrink-0 ${
                      activePlan.plan.acceptance_mode === 'no_dev' ? 'text-[#64748B]' : 'text-[#16A34A]'
                    }`}
                  />
                  <span>
                    {activePlan.plan.acceptance_mode === 'no_dev'
                      ? 'Nghiệm thu: Kiểm tra logic & bằng chứng (Không chạy dev)'
                      : 'Nghiệm thu thực tế: Chạy dev + video mẫu (Carbon)'}
                  </span>
                </div>
                {activePlan.plan.acceptance_scenario_vi && (
                  <div className="text-[12.5px] text-[#334155] leading-snug">
                    {activePlan.plan.acceptance_scenario_vi}
                  </div>
                )}
              </BridgeCard>
            )}

            {activePlan.plan.raw_plan_markdown && (
              <BridgeCard>
                <button
                  type="button"
                  onClick={() => setShowRawPlanMd((v) => !v)}
                  className="w-full flex items-center justify-between text-[12.5px] font-bold text-[#0F172A]"
                >
                  <span>Nội dung kế hoạch đầy đủ (Markdown)</span>
                  {showRawPlanMd ? (
                    <ChevronUp className="w-4 h-4 text-[#64748B]" />
                  ) : (
                    <ChevronDown className="w-4 h-4 text-[#64748B]" />
                  )}
                </button>
                {showRawPlanMd && (
                  <div className="pt-2 border-t border-[#E2E8F0]">
                    <MarkdownView content={activePlan.plan.raw_plan_markdown} />
                  </div>
                )}
              </BridgeCard>
            )}
          </div>
        )}
      </BottomSheet>
    </div>
  );
};

const ChatMessageImageGrid: React.FC<{
  images: MobileChatImageDto[];
  onPreview: (url: string, name: string) => void;
}> = ({ images, onPreview }) => {
  const store = useBridgeStore();
  const [blobUrls, setBlobUrls] = useState<Record<string, string>>({});

  useEffect(() => {
    let alive = true;
    for (const img of images) {
      if (blobUrls[img.image_id]) continue;
      void store.fetchChatImageBlob(img).then((res) => {
        if (alive && res?.url) {
          setBlobUrls((prev) => ({ ...prev, [img.image_id]: res.url }));
        }
      });
    }
    return () => {
      alive = false;
    };
  }, [images, store, blobUrls]);

  const colsClass =
    images.length === 1 ? 'grid-cols-1 max-w-[240px]' : images.length === 2 ? 'grid-cols-2 max-w-[260px]' : 'grid-cols-3 max-w-[280px]';

  return (
    <div data-testid="chat-message-images" className={`grid ${colsClass} gap-1.5 w-full`}>
      {images.map((img) => {
        const url = blobUrls[img.image_id];
        return (
          <button
            key={img.image_id}
            type="button"
            onClick={() => url && onPreview(url, img.file_name)}
            className={`relative ${
              images.length === 1 ? 'max-h-[220px] min-h-[72px]' : 'aspect-square'
            } rounded-xl border border-[#CBD5E1] bg-[#F8FAFC] overflow-hidden flex items-center justify-center`}
          >
            {url ? (
              <img
                src={url}
                alt={img.file_name}
                className={
                  images.length === 1
                    ? 'w-full max-h-[220px] h-auto object-contain'
                    : 'w-full h-full object-contain'
                }
              />
            ) : (
              <Loader2 className="w-4 h-4 text-[#64748B] animate-spin" />
            )}
          </button>
        );
      })}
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
  const [showTechDetail, setShowTechDetail] = useState(false);
  const [previewImg, setPreviewImg] = useState<{ url: string; name: string } | null>(null);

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
      <div className="shrink-0 w-full max-w-full min-w-0 flex flex-col items-end gap-1 pl-10">
        {msg.images && msg.images.length > 0 && (
          <ChatMessageImageGrid images={msg.images} onPreview={(url, name) => setPreviewImg({ url, name })} />
        )}
        <div className="bg-[#2563EB] text-white rounded-[16px] px-3.5 py-2.5 text-[14px] whitespace-pre-wrap break-words [overflow-wrap:anywhere] leading-snug max-w-full min-w-0">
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
        <BottomSheet
          open={Boolean(previewImg)}
          title={previewImg?.name || 'Xem ảnh'}
          onClose={() => setPreviewImg(null)}
        >
          {previewImg && (
            <img
              src={previewImg.url}
              alt={previewImg.name}
              className="w-full max-h-[72dvh] object-contain rounded-xl bg-white border border-[#E2E8F0]"
            />
          )}
        </BottomSheet>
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
      className="shrink-0 w-full max-w-full min-w-0 flex rounded-[14px] border"
      style={{
        backgroundColor: isError ? '#FEF2F2' : '#FFFFFF',
        borderColor: isError ? '#FECACA' : '#E2E8F0',
      }}
    >
      <div className="w-[3.5px] shrink-0 rounded-l-[13px]" style={{ backgroundColor: accent }} />
      <div className="flex-1 min-w-0 p-3 flex flex-col gap-2">
        <div className="flex items-start gap-2 min-w-0">
          <SlotIcon slotId={msg.slot_id} size="sm" />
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
            <div className="flex flex-wrap items-center gap-x-1.5 gap-y-0.5 text-[10.5px] text-[#64748B]">
              <span>{msg.sent_time_label || 'Không rõ giờ'}</span>
              {msg.model_badge && (
                <span className="font-mono text-[#475569]">· {msg.model_badge}</span>
              )}
            </div>
          </div>
          {msg.streaming ? (
            <StatusPill text="Đang trả lời" tone="blue" className="shrink-0" />
          ) : msg.status_text ? (
            <StatusPill text={msg.status_text} tone={isError ? 'red' : 'gray'} showDot={false} className="shrink-0" />
          ) : null}
        </div>

        {(msg.flowcard_task_id || msg.flowcard_turn_id || msg.flowcard_step_title) && (
          <div className="shrink-0 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0] p-2.5 flex flex-col gap-1.5">
            <div className="flex items-start justify-between gap-2">
              <div className="min-w-0 flex-1">
                {msg.flowcard_step_title && (
                  <div className="text-[12px] font-bold text-[#0F172A] leading-snug">
                    {msg.flowcard_step_title}
                  </div>
                )}
                <div className="flex flex-wrap items-center gap-1.5 text-[10.5px] text-[#475569] mt-0.5">
                  {msg.flowcard_code && (
                    <span className="font-mono font-bold text-[#2563EB]">{msg.flowcard_code}</span>
                  )}
                  {msg.flowcard_turn_label && <span>· {msg.flowcard_turn_label}</span>}
                </div>
              </div>
              {msg.flowcard_status_label && (
                <StatusPill
                  text={msg.flowcard_status_label}
                  tone={msg.flowcard_status_tone || 'gray'}
                  className="shrink-0"
                />
              )}
            </div>
            {(msg.flowcard_executed_at || msg.flowcard_result_at) && (
              <div className="text-[10.5px] text-[#64748B]">
                {msg.flowcard_executed_at && <span>Thực thi: {msg.flowcard_executed_at}</span>}
                {msg.flowcard_executed_at && msg.flowcard_result_at && <span> · </span>}
                {msg.flowcard_result_at && <span>Kết quả: {msg.flowcard_result_at}</span>}
              </div>
            )}
            {msg.flowcard_missing_note && (
              <div className="text-[11px] text-[#92400E] bg-[#FEF3C7] border border-[#FDE68A] rounded-lg px-2 py-1">
                {msg.flowcard_missing_note}
              </div>
            )}
            {msg.flowcard_task_id && (
              <button
                type="button"
                onClick={() => store.navigateToWorkflowStep(msg.flowcard_task_id!)}
                className="tap-scale w-full py-1.5 rounded-lg bg-white border border-[#BFDBFE] text-[11.5px] font-bold text-[#2563EB] inline-flex items-center justify-center gap-1"
              >
                <ArrowUpRight className="w-3.5 h-3.5" />
                Mở lượt Flowcard
              </button>
            )}
          </div>
        )}

        {(msg.is_long_report || msg.report_summary_headline) && !msg.streaming && (
          <div className="shrink-0 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0] p-2.5 flex flex-col gap-2">
            <div className="flex items-start justify-between gap-2">
              <div className="text-[12.5px] font-bold text-[#0F172A] leading-snug flex-1 min-w-0">
                {msg.report_summary_headline || 'Tóm tắt báo cáo kiểm tra'}
              </div>
              {msg.report_verdict_label && (
                <StatusPill
                  text={msg.report_verdict_label}
                  tone={msg.report_verdict_tone || 'gray'}
                  className="shrink-0"
                />
              )}
            </div>
            {msg.report_summary_impact && (
              <div className="text-[12px] text-[#334155] leading-snug">{msg.report_summary_impact}</div>
            )}
            {msg.report_summary_action && (
              <div className="rounded-lg bg-[#FEF3C7] border border-[#FDE68A] px-2.5 py-1.5 text-[11.5px] font-semibold text-[#92400E]">
                👉 {msg.report_summary_action}
              </div>
            )}
            <button
              type="button"
              onClick={() => setShowTechDetail((v) => !v)}
              className="w-full py-1.5 rounded-lg bg-white border border-[#CBD5E1] text-[11.5px] font-bold text-[#2563EB] inline-flex items-center justify-center gap-1"
            >
              {showTechDetail ? (
                <>
                  Thu gọn chi tiết kỹ thuật
                  <ChevronUp className="w-3.5 h-3.5" />
                </>
              ) : (
                <>
                  Xem chi tiết kiểm tra (đã thu gọn)
                  <ChevronDown className="w-3.5 h-3.5" />
                </>
              )}
            </button>
          </div>
        )}

        {(!(msg.is_long_report || msg.report_summary_headline) || showTechDetail || msg.streaming) && (
          <>
            <div className={!agentExpanded ? 'relative shrink-0 w-full max-w-full min-w-0 max-h-[240px] overflow-hidden' : 'shrink-0 w-full max-w-full min-w-0 break-words [overflow-wrap:anywhere]'}>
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
          </>
        )}

        {msg.plan_card && (
          <div
            className="shrink-0 w-full rounded-xl border p-3 flex flex-col gap-2"
            style={{
              backgroundColor: msg.plan_card.linked_task_id ? '#F0FDF4' : '#F8FAFC',
              borderColor: msg.plan_card.linked_task_id ? '#BBF7D0' : '#BFDBFE',
            }}
          >
            <div className="flex items-start justify-between gap-2">
              <div className="flex items-start gap-2 min-w-0 flex-1">
                <div
                  className="w-7 h-7 rounded-lg flex items-center justify-center shrink-0 mt-0.5"
                  style={{
                    backgroundColor: msg.plan_card.linked_task_id ? '#DCFCE7' : '#DBEAFE',
                    color: msg.plan_card.linked_task_id ? '#15803D' : '#2563EB',
                  }}
                >
                  <FileText className="w-4 h-4" />
                </div>
                <div className="min-w-0 flex-1">
                  <div className="text-[13px] font-bold text-[#0F172A] leading-snug">
                    {msg.plan_card.display_title || msg.plan_card.title}
                  </div>
                  <div className="text-[11px] text-[#64748B] mt-0.5">
                    {msg.plan_card.steps_summary.length} bước · Phạm vi {msg.plan_card.target_paths.length} tệp
                  </div>
                </div>
              </div>
              <StatusPill
                text={msg.plan_card.linked_task_id ? 'Đã tạo quy trình' : 'Chờ phê duyệt'}
                tone={msg.plan_card.linked_task_id ? 'green' : 'amber'}
                className="shrink-0"
              />
            </div>

            {msg.plan_card.objective && (
              <div className="text-[12px] text-[#334155] line-clamp-2 leading-snug">
                {msg.plan_card.objective}
              </div>
            )}

            {!msg.plan_card.is_valid && msg.plan_card.validation_warning && (
              <div className="text-[11px] font-semibold text-[#92400E] bg-[#FEF3C7] border border-[#FDE68A] rounded-lg px-2 py-1">
                ⚠️ {msg.plan_card.validation_warning}
              </div>
            )}

            {msg.plan_card.linked_task_id ? (
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => onOpenPlan(msg.plan_card!, msg)}
                  className="flex-1 py-2 rounded-xl bg-white border border-[#CBD5E1] text-[12px] font-bold text-[#0F172A]"
                >
                  Xem kế hoạch
                </button>
                <button
                  type="button"
                  onClick={() => store.navigateToWorkflowStep(msg.plan_card!.linked_task_id)}
                  className="flex-1 py-2 rounded-xl bg-[#16A34A] text-white text-[12px] font-bold inline-flex items-center justify-center gap-1"
                >
                  Mở {msg.plan_card.linked_task_id}
                  <ChevronRight className="w-3.5 h-3.5" />
                </button>
              </div>
            ) : (
              <button
                type="button"
                onClick={() => onOpenPlan(msg.plan_card!, msg)}
                className="tap-scale w-full py-2.5 rounded-xl bg-[#2563EB] text-white text-[12.5px] font-bold"
              >
                Xem chi tiết &amp; Phê duyệt
              </button>
            )}
          </div>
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
