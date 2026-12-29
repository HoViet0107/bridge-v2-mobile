import React, { useEffect, useMemo, useState } from 'react';
import {
  AlertTriangle,
  Check,
  CheckCircle2,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Clock,
  Copy,
  Download,
  EyeOff,
  FileAudio,
  FileCode2,
  FileImage,
  FileText,
  FileVideo,
  Forward,
  GitBranch,
  Globe,
  ListChecks,
  Loader2,
  Paperclip,
  Pause,
  Play,
  QrCode,
  RefreshCw,
  RotateCcw,
  Share2,
  ShieldCheck,
  SlidersHorizontal,
  Sparkles,
  Square,
  Wand2,
  WifiOff,
  XCircle,
} from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { toneColors, workStatusPalette } from '../core/theme';
import type {
  MobileOriginalStepDto,
  MobileStepAttachmentDto,
  MobileTaskSummaryDto,
  MobileWorkflowAcceptanceDto,
  MobileWorkflowTurnDto,
} from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import { MarkdownView } from '../components/MarkdownView';
import {
  BottomSheet,
  BridgeCard,
  BusyButton,
  EmptyStateCard,
  SearchInputBar,
  SlotIdentityChip,
  StatusPill,
} from '../components/UiAtoms';

type FilterKey = 'all' | 'blocked' | 'running' | 'done';

export const WorkflowsView: React.FC = () => {
  const store = useBridgeStore();
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState<FilterKey>('all');

  const wf = store.state.workflows;

  useEffect(() => {
    if (store.pendingFocusTaskId) {
      store.setViewedWorkflowId(store.pendingFocusTaskId);
    }
  }, [store.pendingFocusTaskId, store]);

  const sortedTasks = useMemo(() => {
    return [...wf.tasks].sort((a, b) => {
      const ta = a.created_at || a.updated_at || '';
      const tb = b.created_at || b.updated_at || '';
      if (ta && tb && ta !== tb) return tb.localeCompare(ta);
      if (a.task_id === wf.active_task_id) return -1;
      if (b.task_id === wf.active_task_id) return 1;
      return a.task_id.localeCompare(b.task_id);
    });
  }, [wf.tasks, wf.active_task_id]);

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    return sortedTasks.filter((t) => {
      const s = t.state.toLowerCase();
      if (filter === 'blocked') {
        const hit =
          s.includes('pause') ||
          s.includes('block') ||
          s.includes('wait') ||
          Boolean(t.blocker_reason) ||
          (t.task_id === wf.active_task_id && (wf.attention_steps_count > 0 || wf.reverify_steps_count > 0));
        if (!hit) return false;
      } else if (filter === 'running') {
        const partial = t.total_steps > 1 && t.completed_steps < t.total_steps;
        const hit =
          s.includes('run') || s.includes('progress') || s.includes('ready') || (partial && !s.includes('cancel') && !s.includes('fail'));
        if (!hit) return false;
      } else if (filter === 'done') {
        if (t.total_steps > 1 && t.completed_steps < t.total_steps) return false;
        if (!(t.user_accepted || s.includes('complete') || s.includes('accept'))) return false;
      }
      if (!q) return true;
      return (
        t.task_id.toLowerCase().includes(q) ||
        t.title.toLowerCase().includes(q) ||
        t.objective.toLowerCase().includes(q) ||
        t.target_paths.some((p) => p.toLowerCase().includes(q))
      );
    });
  }, [sortedTasks, filter, search, wf.active_task_id, wf.attention_steps_count, wf.reverify_steps_count]);

  if (store.viewedWorkflowId) {
    return (
      <WorkflowDetailTimeline
        taskId={store.viewedWorkflowId}
        onBack={() => store.setViewedWorkflowId(null)}
      />
    );
  }

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3.5 min-w-0">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-[22px] font-bold text-[#0F172A]">Quy trình</h1>
            <p className="text-[12.5px] text-[#475569]">Theo dõi từng bước rõ ràng, xử lý 1 chạm</p>
          </div>
          {wf.attention_steps_count + wf.reverify_steps_count > 0 && (
            <StatusPill text={`${wf.attention_steps_count + wf.reverify_steps_count} cần xử lý`} tone="amber" />
          )}
        </div>

        <SearchInputBar
          value={search}
          onChange={setSearch}
          placeholder="Tìm mã TASK, tiêu đề hoặc đường dẫn tệp..."
        />

        <div className="flex gap-1.5 overflow-x-auto no-scrollbar">
          {[
            { id: 'all' as const, label: 'Tất cả' },
            { id: 'blocked' as const, label: 'Cần xử lý' },
            { id: 'running' as const, label: 'Đang chạy' },
            { id: 'done' as const, label: 'Đã xong' },
          ].map((c) => (
            <button
              key={c.id}
              type="button"
              onClick={() => setFilter(c.id)}
              className={`px-3 py-1.5 rounded-full text-[12px] font-semibold border whitespace-nowrap ${
                filter === c.id
                  ? 'bg-[#2563EB] text-white border-[#2563EB]'
                  : 'bg-white text-[#475569] border-[#E2E8F0]'
              }`}
            >
              {c.label}
            </button>
          ))}
        </div>

        {wf.active_task_id && (wf.attention_steps_count > 0 || wf.reverify_steps_count > 0) && (
          <button
            type="button"
            onClick={() => store.setViewedWorkflowId(wf.active_task_id)}
            className="w-full text-left"
          >
            <BridgeCard bg="#FEF3C7" border="#FDE68A">
              <div className="flex items-start gap-2.5">
                <AlertTriangle className="w-5 h-5 text-[#D97706] shrink-0 mt-0.5" />
                <div className="min-w-0 flex-1">
                  <div className="text-[13px] font-bold text-[#0F172A]">
                    {wf.active_task_id} · {wf.attention_step_number > 0 ? `Bước ${wf.attention_step_number}` : 'Quy trình'} cần bạn xử lý
                  </div>
                  <div className="text-[12px] text-[#475569] line-clamp-2 mt-0.5">
                    {wf.attention_callout || wf.banner_text}
                  </div>
                </div>
                <span className="text-[12px] font-bold text-[#2563EB] shrink-0">Mở ›</span>
              </div>
            </BridgeCard>
          </button>
        )}

        {!store.endpoint ? (
          <EmptyStateCard
            icon={<QrCode className="w-8 h-8" />}
            title="Chưa kết nối với Bridge PC"
            message="Quét mã QR trên PC để đồng bộ danh sách quy trình và kiểm chứng."
            actionLabel="Ghép nối ngay"
            onAction={() => store.setShowPairingSheet(true)}
          />
        ) : filtered.length === 0 ? (
          <EmptyStateCard
            icon={<GitBranch className="w-8 h-8" />}
            title="Không có quy trình phù hợp"
            message="Lập kế hoạch mới ở tab Tương tác hoặc đổi bộ lọc tìm kiếm."
            actionLabel={filter !== 'all' || search ? 'Xem tất cả' : undefined}
            onAction={() => {
              setFilter('all');
              setSearch('');
            }}
          />
        ) : (
          <div className="flex flex-col gap-2.5">
            {filtered.map((task) => (
              <WorkflowSummaryCard
                key={task.task_id}
                task={task}
                isActive={task.task_id === wf.active_task_id}
                attentionCount={task.task_id === wf.active_task_id ? wf.attention_steps_count : 0}
                passedOverride={task.task_id === wf.active_task_id ? wf.passed_steps_count : undefined}
                totalOverride={task.task_id === wf.active_task_id ? wf.total_steps : undefined}
                onClick={() => store.setViewedWorkflowId(task.task_id)}
              />
            ))}
          </div>
        )}
      </div>
    </div>
  );
};

const WorkflowSummaryCard: React.FC<{
  task: MobileTaskSummaryDto;
  isActive: boolean;
  attentionCount: number;
  passedOverride?: number;
  totalOverride?: number;
  onClick: () => void;
}> = ({ task, isActive, attentionCount, passedOverride, totalOverride, onClick }) => {
  const total = Math.max(totalOverride ?? task.total_steps, 1);
  const done = Math.min(passedOverride ?? task.completed_steps, total);
  const allDone = done >= total;
  const accepted = allDone && task.user_accepted;
  const wp = task.state_tone ? toneColors(task.state_tone) : workStatusPalette(task.state, accepted);
  const pct = Math.max(4, Math.round((done / total) * 100));

  return (
    <button type="button" onClick={onClick} className="w-full text-left">
      <BridgeCard border={isActive ? '#BFDBFE' : '#E2E8F0'}>
        <div className="flex items-start justify-between gap-2">
          <span className="text-[11px] font-mono font-bold text-[#2563EB] bg-[#EFF6FF] px-2 py-0.5 rounded-full truncate">
            {task.created_at_label ? `${task.created_at_label} · ${task.task_id}` : task.task_id}
          </span>
          <span
            className="text-[11px] font-semibold px-2 py-0.5 rounded-full whitespace-nowrap shrink-0"
            style={{ color: wp.fg, backgroundColor: wp.bg, border: `1px solid ${wp.border}` }}
          >
            {task.state_label || 'Đang theo dõi'}
          </span>
        </div>
        <div className="text-[14.5px] font-bold text-[#0F172A] leading-snug">
          {task.display_title || task.title || task.objective}
        </div>
        {task.blocker_reason && !accepted && (
          <div className="text-[12px] text-[#D97706] line-clamp-2">{task.blocker_reason}</div>
        )}
        <div className="flex flex-col gap-1">
          <div className="flex justify-between text-[11.5px]">
            <span className="font-semibold text-[#475569]">
              Tiến độ: {done}/{total} bước
            </span>
            {attentionCount > 0 && (
              <span className="font-bold text-[#D97706]">{attentionCount} cần xử lý</span>
            )}
          </div>
          <div className="h-1.5 rounded-full bg-[#F1F5F9] overflow-hidden">
            <div
              className="h-full rounded-full"
              style={{
                width: `${pct}%`,
                backgroundColor: accepted ? '#16A34A' : attentionCount > 0 ? '#D97706' : '#2563EB',
              }}
            />
          </div>
        </div>
        <div className="flex items-center justify-between text-[11.5px]">
          <span className="text-[#64748B]">{task.target_paths.length} tệp mục tiêu</span>
          <span className="font-bold text-[#2563EB]">Xem các bước ›</span>
        </div>
      </BridgeCard>
    </button>
  );
};

const WorkflowDetailTimeline: React.FC<{ taskId: string; onBack: () => void }> = ({ taskId, onBack }) => {
  const store = useBridgeStore();
  const wf = store.state.workflows;
  const isSyncedActive = wf.active_task_id === taskId || wf.original_steps.some((s) => s.task_id === taskId);
  const summary = wf.tasks.find((t) => t.task_id === taskId);

  const [detailStep, setDetailStep] = useState<MobileOriginalStepDto | null>(null);
  const [permStep, setPermStep] = useState<MobileOriginalStepDto | null>(null);
  const [turnSel, setTurnSel] = useState<{ step: MobileOriginalStepDto; turn: MobileWorkflowTurnDto } | null>(null);
  const [adjustAnchor, setAdjustAnchor] = useState<string | null>(null);
  const [previewAtt, setPreviewAtt] = useState<MobileStepAttachmentDto | null>(null);
  const [confirmStop, setConfirmStop] = useState(false);

  const totalSteps = Math.max(wf.total_steps, wf.original_steps.length, 1);
  const passed = Math.min(wf.passed_steps_count, totalSteps);
  const allDone = passed >= totalSteps && wf.attention_steps_count === 0;
  const wp = isSyncedActive && wf.active_task_state_tone
    ? toneColors(wf.active_task_state_tone)
    : summary?.state_tone
    ? toneColors(summary.state_tone)
    : workStatusPalette(summary?.state ?? '', allDone && wf.user_accepted);

  const isRunning = wf.control_state.toLowerCase().includes('run') || wf.action_busy;
  const curMode = wf.execution_mode.toLowerCase();
  const isAuto = ['selected_task', 'bounded_auto', 'auto'].includes(curMode);
  const canAdjust = wf.original_steps.some((s) => !s.counts_as_passed);

  useEffect(() => {
    if (store.pendingFocusTaskId) {
      const el = document.getElementById(`step-${store.pendingFocusTaskId}`);
      if (el) el.scrollIntoView({ behavior: 'smooth', block: 'center' });
      store.clearPendingFocusTask();
    }
  }, [store.pendingFocusTaskId, isSyncedActive, store]);

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <div className="sticky top-0 z-20 bg-white border-b border-[#E2E8F0] safe-pt">
        <div className="px-2 py-2 flex items-center gap-2">
          <button
            type="button"
            onClick={onBack}
            className="inline-flex items-center gap-0.5 px-1.5 h-10 text-[#2563EB] font-semibold text-[14.5px] shrink-0"
          >
            <ChevronLeft className="w-5 h-5" />
            Quay lại
          </button>
          <div className="min-w-0 flex-1">
            <div className="text-[13.5px] font-bold text-[#0F172A] leading-snug line-clamp-2">
              {isSyncedActive
                ? wf.workflow_group_title || wf.active_task_title || summary?.title || 'Chi tiết quy trình'
                : summary?.display_title || summary?.title || taskId}
            </div>
            <div className="text-[10.5px] font-mono text-[#64748B] truncate">
              {isSyncedActive && wf.created_at_full_label
                ? `Tạo lúc ${wf.created_at_full_label}`
                : summary?.created_at_full_label
                ? `Tạo lúc ${summary.created_at_full_label}`
                : taskId}
            </div>
          </div>
          <span
            className="text-[10.5px] font-bold px-2 py-1 rounded-full whitespace-nowrap shrink-0"
            style={{ color: wp.fg, backgroundColor: wp.bg, border: `1px solid ${wp.border}` }}
          >
            {isSyncedActive ? wf.active_task_state_label || 'Đang xử lý' : summary?.state_label || 'Chỉ đọc'}
          </span>
        </div>
      </div>

      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3.5 min-w-0">
        {!store.isConnectedToPc && (
          <BridgeCard bg="#FEF3C7" border="#FDE68A">
            <div className="flex items-start gap-2.5">
              <WifiOff className="w-5 h-5 text-[#D97706] shrink-0 mt-0.5" />
              <div>
                <div className="text-[12.5px] font-bold text-[#92400E]">Mất kết nối với Bridge PC</div>
                <div className="text-[11.5px] text-[#78350F]">
                  Đang tự kết nối lại. Các nút thao tác ghi tạm khóa an toàn.
                </div>
              </div>
            </div>
          </BridgeCard>
        )}

        {!isSyncedActive ? (
          summary ? (
            <BridgeCard>
              <div className="text-[15px] font-bold text-[#0F172A]">{summary.title || summary.task_id}</div>
              {summary.objective && <div className="text-[13px] text-[#475569]">{summary.objective}</div>}
              <div className="text-[12px] font-semibold text-[#0F172A]">
                {summary.completed_steps}/{summary.total_steps} bước
              </div>
              <BusyButton
                title="Mở làm quy trình hiện tại trên PC"
                variant="primary"
                isBusy={store.isActionBusy(`sel_wf_${summary.task_id}`)}
                disabled={!store.isConnectedToPc}
                fullWidth
                onClick={() =>
                  void store.dispatchCommand(`sel_wf_${summary.task_id}`, 'select_task', { task_id: summary.task_id })
                }
              />
            </BridgeCard>
          ) : (
            <EmptyStateCard
              icon={<FileText className="w-8 h-8" />}
              title={`Không tìm thấy ${taskId}`}
              message="Nhấn Làm mới ở header để tải dữ liệu mới nhất từ PC."
              actionLabel="Làm mới"
              onAction={() => void store.forceFullRefresh()}
            />
          )
        ) : (
          <>
            {/* Top Overview + Auto/Manual Bar */}
            <BridgeCard>
              <div className="flex items-center justify-between gap-2">
                <span className="text-[13px] font-bold text-[#0F172A]">
                  Tiến độ: {passed}/{totalSteps} bước xong
                </span>
                <div className="flex p-0.5 rounded-full bg-[#F1F5F9] border border-[#E2E8F0]">
                  {[
                    { key: 'manual', label: 'Thủ công', active: !isAuto },
                    { key: 'selected_task', label: 'Tự động', active: isAuto },
                  ].map((m) => (
                    <button
                      key={m.key}
                      type="button"
                      disabled={store.isActionBusy('wf_mode') || !store.isConnectedToPc}
                      onClick={() => {
                        if (!m.active) {
                          void store.dispatchCommand('wf_mode', 'set_execution_mode', { mode: m.key });
                        }
                      }}
                      className={`px-2.5 py-1 rounded-full text-[11px] font-bold ${
                        m.active ? 'bg-[#2563EB] text-white' : 'text-[#475569]'
                      }`}
                    >
                      {m.label}
                    </button>
                  ))}
                </div>
              </div>
              <div className="h-2 rounded-full bg-[#F1F5F9] overflow-hidden">
                <div
                  className="h-full rounded-full transition-all"
                  style={{
                    width: `${Math.max(4, Math.round((passed / totalSteps) * 100))}%`,
                    backgroundColor: allDone ? '#16A34A' : wf.attention_steps_count > 0 ? '#D97706' : '#2563EB',
                  }}
                />
              </div>
              <div className="flex flex-wrap gap-1.5">
                <StatusPill text={`${passed} đã xong`} tone={allDone ? 'green' : 'blue'} showDot={false} />
                {wf.attention_steps_count > 0 && (
                  <StatusPill text={`${wf.attention_steps_count} cần xử lý`} tone="amber" />
                )}
                {wf.pending_steps_count > 0 && (
                  <StatusPill text={`${wf.pending_steps_count} đang chờ`} tone="gray" showDot={false} />
                )}
              </div>

              {(wf.is_paused || isRunning || (wf.can_run_primary && wf.attention_steps_count === 0)) && (
                <div className="grid grid-cols-2 gap-2 pt-1 border-t border-[#E2E8F0]">
                  {wf.is_paused ? (
                    <BusyButton
                      title="Tiếp tục chạy"
                      icon={<Play className="w-4 h-4" />}
                      variant="primary"
                      isBusy={store.isActionBusy('wf_resume')}
                      disabled={!store.isConnectedToPc}
                      className="col-span-2"
                      onClick={() => void store.dispatchCommand('wf_resume', 'resume_orchestration')}
                    />
                  ) : isRunning ? (
                    <>
                      <BusyButton
                        title="Tạm dừng"
                        icon={<Pause className="w-4 h-4" />}
                        variant="amber"
                        isBusy={store.isActionBusy('wf_pause')}
                        disabled={!store.isConnectedToPc}
                        onClick={() => void store.dispatchCommand('wf_pause', 'pause_orchestration')}
                      />
                      <BusyButton
                        title="Dừng hẳn"
                        icon={<Square className="w-4 h-4" />}
                        variant="danger"
                        isBusy={wf.is_cancelling || store.isActionBusy('wf_cancel')}
                        disabled={!store.isConnectedToPc}
                        onClick={() => setConfirmStop(true)}
                      />
                    </>
                  ) : (
                    <BusyButton
                      title={wf.run_button_label || 'Chạy bước tiếp theo'}
                      icon={<Play className="w-4 h-4" />}
                      variant="primary"
                      isBusy={store.isActionBusy('wf_run') || wf.action_busy}
                      disabled={!store.isConnectedToPc}
                      className="col-span-2"
                      onClick={() =>
                        void store.dispatchCommand('wf_run', 'run_primary_step', { task_id: wf.active_task_id })
                      }
                    />
                  )}
                </div>
              )}

              {canAdjust && (
                <BusyButton
                  title="Điều chỉnh kế hoạch"
                  icon={<SlidersHorizontal className="w-4 h-4" />}
                  variant="outline"
                  disabled={!store.isConnectedToPc}
                  fullWidth
                  onClick={() => {
                    const anchor =
                      wf.attention_task_id ||
                      wf.original_steps.find((s) => !s.counts_as_passed)?.task_id ||
                      wf.active_task_id;
                    setAdjustAnchor(anchor);
                  }}
                />
              )}
            </BridgeCard>

            {/* Carbon Dev Acceptance Card */}
            {wf.workflow_acceptance && wf.workflow_acceptance.visible && (
              <WorkflowAcceptanceCard acc={wf.workflow_acceptance} />
            )}

            {/* Vertical Step Flowcard Timeline */}
            <div className="flex flex-col gap-3">
              <div className="text-[14.5px] font-bold text-[#0F172A]">
                Lộ trình các bước ({wf.original_steps.length})
              </div>
              {wf.original_steps.map((step, idx) => (
                <StepFlowcard
                  key={step.task_id}
                  step={step}
                  isLast={idx === wf.original_steps.length - 1}
                  actionBusy={wf.action_busy}
                  onOpenDetail={() => setDetailStep(step)}
                  onOpenPermissions={() => setPermStep(step)}
                  onOpenAdjust={() => setAdjustAnchor(step.task_id)}
                  onSelectTurn={(turn) => setTurnSel({ step, turn })}
                  onPreviewAtt={(att) => setPreviewAtt(att)}
                />
              ))}
            </div>
            {((store.state.v4_agent_messages && store.state.v4_agent_messages.length > 0) ||
              (store.state.v4_delegations && store.state.v4_delegations.length > 0)) && (
              <BridgeCard bg="#F8FBFF" border="#BFDBFE">
                <div className="text-[12.5px] font-bold text-[#1E3A8A] mb-1.5">
                  Hoạt động nhóm &amp; Ủy quyền (V4.0)
                </div>
                {(store.state.v4_delegations || [])
                  .filter((d) => !wf.active_task_id || d.task_id === wf.active_task_id)
                  .slice(0, 2)
                  .map((d) => (
                    <div key={d.delegation_id} className="text-[11px] text-[#1E40AF] mb-1">
                      Ủy quyền: <b>{d.delegation_id}</b> (rev {d.revision}) · {d.status}
                    </div>
                  ))}
                <div className="flex flex-col gap-1 max-h-[180px] overflow-y-auto">
                  {(store.state.v4_agent_messages || [])
                    .filter((m) => !wf.active_task_id || !m.task_id || m.task_id === wf.active_task_id)
                    .slice(0, 8)
                    .map((m) => (
                      <div key={m.message_id} className="text-[11px] text-[#334155] border-t border-[#E2E8F0] pt-1">
                        <b>{m.sender}</b> → <b>{m.recipient}</b> [{m.kind}]: {m.summary}
                      </div>
                    ))}
                </div>
              </BridgeCard>
            )}
          </>
        )}
      </div>

      {/* Confirm Stop Modal */}
      <BottomSheet open={confirmStop} title="Dừng lượt đang chạy?" onClose={() => setConfirmStop(false)}>
        <div className="text-[13px] text-[#475569]">
          Thao tác này dừng lượt đang chạy nhưng giữ nguyên toàn bộ các bước đã hoàn thành.
        </div>
        <div className="grid grid-cols-2 gap-2">
          <BusyButton title="Không" variant="outline" onClick={() => setConfirmStop(false)} />
          <BusyButton
            title="Dừng ngay"
            variant="danger"
            onClick={() => {
              setConfirmStop(false);
              void store.dispatchCommand('wf_cancel', 'cancel_orchestration');
            }}
          />
        </div>
      </BottomSheet>

      {/* Permission Request Checklist Sheet */}
      {permStep && (
        <PermissionChecklistSheet
          step={permStep}
          onClose={() => setPermStep(null)}
        />
      )}

      {/* Plan Adjustment Sheet */}
      {adjustAnchor && (
        <PlanAdjustmentSheet
          anchorTaskId={adjustAnchor}
          onClose={() => setAdjustAnchor(null)}
        />
      )}

      {/* Turn Report Sheet */}
      {turnSel && (
        <TurnReportSheet
          step={turnSel.step}
          initialTurn={turnSel.turn}
          onClose={() => setTurnSel(null)}
        />
      )}

      {/* Flowcard Detail + Read-only Ask Codex + Scope Picker */}
      {detailStep && (
        <FlowcardDetailSheet
          step={detailStep}
          onClose={() => setDetailStep(null)}
          onOpenPermissions={() => {
            const target = detailStep;
            setDetailStep(null);
            setPermStep(target);
          }}
          onOpenTurn={(t) => {
            setDetailStep(null);
            setTurnSel({ step: detailStep, turn: t });
          }}
        />
      )}

      {/* Evidence Attachment Preview Sheet */}
      {previewAtt && (
        <AttachmentPreviewSheet attachment={previewAtt} onClose={() => setPreviewAtt(null)} />
      )}
    </div>
  );
};

const WorkflowAcceptanceCard: React.FC<{ acc: MobileWorkflowAcceptanceDto }> = ({ acc }) => {
  const store = useBridgeStore();
  const [showReport, setShowReport] = useState(false);
  const busyRun = acc.status === 'running' || store.isActionBusy(`acc_run_${acc.root_task_id}`);
  const busyConfirm = store.isActionBusy(`acc_ok_${acc.root_task_id}`);

  const tone = acc.user_accepted
    ? 'green'
    : acc.status === 'passed'
    ? 'green'
    : acc.status === 'failed'
    ? 'red'
    : acc.status === 'running'
    ? 'blue'
    : 'amber';

  return (
    <BridgeCard
      bg={acc.user_accepted ? '#F0FDF4' : '#EFF6FF'}
      border={acc.user_accepted ? '#BBF7D0' : '#BFDBFE'}
    >
      <div className="flex items-start justify-between gap-2">
        <div className="flex items-center gap-2 min-w-0">
          <ShieldCheck className="w-5 h-5 text-[#2563EB] shrink-0" />
          <div className="text-[14px] font-bold text-[#0F172A] truncate">
            Nghiệm thu & Kiểm thử ({acc.active_slot_label || 'Carbon'})
          </div>
        </div>
        <StatusPill
          text={
            acc.user_accepted
              ? 'Đã nghiệm thu'
              : acc.status === 'running'
              ? 'Đang kiểm thử...'
              : acc.status === 'passed'
              ? 'Đạt kiểm thử'
              : acc.status === 'blocked'
              ? 'Bị chặn'
              : acc.status === 'needs_review'
              ? 'Cần xem lại'
              : acc.status === 'failed'
              ? 'Chưa đạt'
              : 'Sẵn sàng'
          }
          tone={tone}
        />
      </div>

      {acc.scenario_vi && (
        <div className="text-[12.5px] text-[#334155] leading-snug">{acc.scenario_vi}</div>
      )}

      {acc.acceptance_mode === 'dev_video' && acc.video_options.length > 0 && (
        <div className="flex flex-col gap-1.5">
          <div className="text-[11.5px] font-bold text-[#0F172A]">Chọn video mẫu (~1 phút):</div>
          <div className="flex flex-col gap-1.5">
            {acc.video_options.map((v) => {
              const sel = acc.selected_video_id === v.video_id;
              return (
                <button
                  key={v.video_id}
                  type="button"
                  disabled={!store.isConnectedToPc || busyRun || acc.status === 'failed' || acc.status === 'running'}
                  onClick={() =>
                    void store.dispatchCommand(
                      `sel_vid_${acc.root_task_id}`,
                      'streamlined_select_acceptance_video',
                      { task_id: acc.root_task_id, video_id: v.video_id },
                      { successToast: '' },
                    )
                  }
                  className={`tap-scale w-full text-left px-3 py-2.5 rounded-xl border flex items-start gap-2.5 ${
                    sel
                      ? 'bg-white border-[#2563EB] shadow-sm'
                      : 'bg-white/75 border-[#CBD5E1]'
                  }`}
                >
                  <span
                    className={`w-4 h-4 rounded-full border-2 flex items-center justify-center shrink-0 mt-0.5 ${
                      sel ? 'border-[#2563EB]' : 'border-[#94A3B8]'
                    }`}
                  >
                    {sel && <span className="w-2 h-2 rounded-full bg-[#2563EB]" />}
                  </span>
                  <div className="min-w-0 flex-1">
                    <div className="text-[12px] font-bold text-[#0F172A] break-words leading-snug">
                      {v.label}
                    </div>
                    {v.path_hint && (
                      <div className="text-[10.5px] font-mono text-[#64748B] truncate mt-0.5">{v.path_hint}</div>
                    )}
                  </div>
                </button>
              );
            })}
          </div>
        </div>
      )}

      {acc.progress_line && (
        <div className="text-[12px] text-[#1E3A8A] font-medium">{acc.progress_line}</div>
      )}

      {acc.verdict_summary_vi && (
        <div className="text-[12px] text-[#0F172A] bg-white p-2.5 rounded-xl border border-[#E2E8F0]">
          {acc.verdict_summary_vi}
        </div>
      )}

      {acc.report_markdown && (
        <div className="flex flex-col gap-2">
          <div className="flex items-center justify-between gap-2">
            <button
              type="button"
              onClick={() => setShowReport((v) => !v)}
              className="text-[12px] font-bold text-[#2563EB] inline-flex items-center gap-1"
            >
              {showReport ? 'Ẩn báo cáo kiểm thử thật' : 'Xem báo cáo kiểm thử thật'}
              {showReport ? <ChevronUp className="w-3.5 h-3.5" /> : <ChevronDown className="w-3.5 h-3.5" />}
            </button>
            <button
              type="button"
              onClick={() =>
                store.copyText(acc.report_markdown, 'Đã chép báo cáo nghiệm thu.', `acc_cp_${acc.root_task_id}`)
              }
              className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-white border border-[#CBD5E1] text-[11px] font-bold text-[#0F172A]"
            >
              {store.copiedKey === `acc_cp_${acc.root_task_id}` ? (
                <Check className="w-3 h-3 text-[#16A34A]" />
              ) : (
                <Copy className="w-3 h-3 text-[#475569]" />
              )}
              {store.copiedKey === `acc_cp_${acc.root_task_id}` ? 'Đã chép' : 'Chép'}
            </button>
          </div>
          {showReport && (
            <div className="p-3 rounded-xl bg-white border border-[#E2E8F0]">
              <MarkdownView content={acc.report_markdown} onCopy={(t) => store.copyText(t)} />
            </div>
          )}
        </div>
      )}

      {!acc.user_accepted && (
        <div className="flex flex-col gap-2">
          <BusyButton
            title={
              acc.status === 'passed' || acc.status === 'failed'
                ? 'Chạy lại kiểm thử với Carbon'
                : 'Chạy nghiệm thu / Kiểm thử (Carbon)'
            }
            busyTitle="Carbon đang kiểm thử..."
            icon={<Play className="w-4 h-4" />}
            variant="primary"
            isBusy={busyRun}
            disabled={!store.isConnectedToPc}
            fullWidth
            onClick={() =>
              void store.dispatchCommand(
                `acc_run_${acc.root_task_id}`,
                'streamlined_run_carbon_acceptance',
                {
                  task_id: acc.root_task_id,
                  video_id: acc.selected_video_id,
                  force_dev_video: acc.acceptance_mode === 'dev_video',
                },
              )
            }
          />
          <BusyButton
            title="Xác nhận Nghiệm thu quy trình"
            icon={<CheckCircle2 className="w-4 h-4" />}
            variant={acc.status === 'passed' || acc.acceptance_mode === 'no_dev' ? 'emerald' : 'outline'}
            isBusy={busyConfirm}
            disabled={!store.isConnectedToPc || busyRun || acc.status === 'failed' || acc.status === 'running'}
            fullWidth
            onClick={() =>
              void store.dispatchCommand(
                `acc_ok_${acc.root_task_id}`,
                'streamlined_confirm_workflow_acceptance',
                { task_id: acc.root_task_id },
              )
            }
          />
        </div>
      )}
    </BridgeCard>
  );
};

const StepFlowcard: React.FC<{
  step: MobileOriginalStepDto;
  isLast: boolean;
  actionBusy: boolean;
  onOpenDetail: () => void;
  onOpenPermissions: () => void;
  onOpenAdjust: () => void;
  onSelectTurn: (t: MobileWorkflowTurnDto) => void;
  onPreviewAtt: (a: MobileStepAttachmentDto) => void;
}> = ({ step, isLast, actionBusy, onOpenDetail, onOpenPermissions, onOpenAdjust, onSelectTurn, onPreviewAtt }) => {
  const store = useBridgeStore();
  const coordName =
    (store.state.settings.coordinator_agent ?? 'codex').toLowerCase() === 'carbon'
      ? 'Carbon'
      : 'Codex';
  const [showTurns, setShowTurns] = useState(false);
  const [expandObj, setExpandObj] = useState(false);
  const [expandAnalysis, setExpandAnalysis] = useState(false);
  const [commitMsg, setCommitMsg] = useState(step.commit_suggestion?.commit_message || '');

  useEffect(() => {
    if (step.commit_suggestion?.commit_message) {
      setCommitMsg(step.commit_suggestion.commit_message);
    }
  }, [step.commit_suggestion?.commit_message]);

  const dot = step.counts_as_passed
    ? toneColors('green')
    : step.needs_attention || step.blocker_case
    ? toneColors('amber')
    : toneColors(step.status_tone);
  const badgeTone = toneColors(step.status_tone);
  const isAnalyzingStep = step.step_analysis?.status === 'loading' || store.isActionBusy(`an_step_${step.task_id}`);
  const perms = step.pending_permission_items ?? [];
  const isScopeSavedReady =
    !step.counts_as_passed &&
    (step.blocker_case === 'scope_saved_ready' ||
      step.scope_expansion?.status === 'approved' ||
      Boolean(step.scope_expansion?.can_run_repair_step));
  const savedExtraPaths =
    step.scope_expansion?.saved_paths && step.scope_expansion.saved_paths.length > 0
      ? step.scope_expansion.saved_paths
      : step.scope_expansion?.proposed_add_paths ?? [];

  return (
    <div id={`step-${step.task_id}`} className="shrink-0 flex gap-2.5 items-stretch">
      <div className="flex flex-col items-center w-7 shrink-0">
        <div
          className="w-7 h-7 rounded-full flex items-center justify-center text-[11.5px] font-bold shrink-0"
          style={{ color: dot.fg, backgroundColor: dot.bg, border: `1.5px solid ${dot.border}` }}
        >
          {step.counts_as_passed ? (
            <Check className="w-3.5 h-3.5" strokeWidth={3} />
          ) : step.needs_attention || step.blocker_case ? (
            '!'
          ) : (
            step.step_number
          )}
        </div>
        {!isLast && (
          <div
            className="w-0.5 flex-1 my-1"
            style={{ backgroundColor: step.counts_as_passed ? '#BBF7D0' : '#E2E8F0' }}
          />
        )}
      </div>

      <div className="flex-1 min-w-0 pb-1">
        <BridgeCard
          border={
            step.counts_as_passed
              ? '#BBF7D0'
              : step.needs_attention || step.blocker_case
              ? '#FDE68A'
              : '#E2E8F0'
          }
        >
          <button type="button" onClick={onOpenDetail} className="w-full text-left flex flex-col gap-1">
            <div className="flex items-start justify-between gap-2">
              <div className="text-[14px] font-bold text-[#0F172A] leading-snug min-w-0 flex-1">
                Bước {step.step_number}: {step.title}
              </div>
              <span
                className="text-[10.5px] font-bold px-2 py-0.5 rounded-full whitespace-nowrap shrink-0 max-w-[46%] truncate"
                style={{ color: badgeTone.fg, backgroundColor: badgeTone.bg, border: `1px solid ${badgeTone.border}` }}
              >
                {isScopeSavedReady ? 'Đã lưu phạm vi' : step.status_label}
              </span>
            </div>
            {(step.latest_actor || step.latest_time_label) && (
              <div className="text-[11px] text-[#64748B]">
                {[step.latest_actor, step.latest_time_label].filter(Boolean).join(' · ')}
              </div>
            )}
          </button>

          {step.counts_as_passed ? (
            <div className="flex flex-col gap-1 p-2.5 rounded-xl bg-[#F0FDF4] text-[12px] text-[#334155]">
              <div className="flex items-start gap-2">
                <CheckCircle2 className="w-4 h-4 text-[#16A34A] shrink-0 mt-0.5" />
                <span className={expandObj ? 'whitespace-pre-wrap' : 'line-clamp-2'}>
                  {step.objective || 'Bước này đã hoàn thành và được khóa xanh an toàn.'}
                </span>
              </div>
              {step.objective && step.objective.length > 140 && (
                <button
                  type="button"
                  onClick={() => setExpandObj((v) => !v)}
                  className="self-start pl-6 text-[11px] font-bold text-[#15803D]"
                >
                  {expandObj ? 'Thu gọn ▴' : 'Xem đầy đủ ▾'}
                </button>
              )}
            </div>
          ) : isScopeSavedReady ? (
            <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[12px] flex flex-col gap-1.5">
              <div className="font-bold text-[#1E3A8A] flex items-start gap-1.5">
                <ShieldCheck className="w-4 h-4 text-[#2563EB] shrink-0 mt-0.5" />
                <span>Đã lưu phạm vi tệp bổ sung ({step.target_paths.length} tệp)</span>
              </div>
              <div className="text-[#334155] leading-snug">
                Quyền mở rộng tệp đã được lưu an toàn. Bấm nút bên dưới để đặc vụ chạy tiếp bước này.
              </div>
              {savedExtraPaths.length > 0 && (
                <div className="text-[11px] font-mono text-[#2563EB] flex flex-col gap-0.5">
                  {savedExtraPaths.slice(0, 6).map((p) => (
                    <span key={p} className="break-words [overflow-wrap:anywhere] leading-snug">• {p}</span>
                  ))}
                  {savedExtraPaths.length > 6 && (
                    <span className="text-[#64748B]">+ {savedExtraPaths.length - 6} tệp khác</span>
                  )}
                </div>
              )}
            </div>
          ) : !step.blocker_case && !step.needs_attention && !step.needs_reverify && !step.needs_reassessment ? (
            <div
              className={`p-2.5 rounded-xl text-[12px] border flex flex-col gap-1 ${
                step.can_start_step
                  ? 'bg-[#EFF6FF] border-[#BFDBFE] text-[#0F172A]'
                  : 'bg-[#F8FAFC] border-[#E2E8F0] text-[#475569]'
              }`}
            >
              <div className="flex items-start gap-1.5 font-semibold">
                {step.can_start_step ? (
                  <Play className="w-3.5 h-3.5 text-[#2563EB] shrink-0 mt-0.5" />
                ) : (
                  <Clock className="w-3.5 h-3.5 text-[#64748B] shrink-0 mt-0.5" />
                )}
                <span>
                  {step.impact_summary ||
                    (step.can_start_step
                      ? 'Các bước trước đã hoàn tất — sẵn sàng bắt đầu.'
                      : 'Đang chờ hoàn tất các bước trước.')}
                </span>
              </div>
              {step.objective && (
                <>
                  <div className={`text-[11.5px] text-[#475569] ${expandObj ? 'whitespace-pre-wrap' : 'line-clamp-2'}`}>
                    {step.objective}
                  </div>
                  {step.objective.length > 140 && (
                    <button
                      type="button"
                      onClick={() => setExpandObj((v) => !v)}
                      className="self-start text-[11px] font-bold text-[#2563EB]"
                    >
                      {expandObj ? 'Thu gọn ▴' : 'Xem đầy đủ ▾'}
                    </button>
                  )}
                </>
              )}
            </div>
          ) : (
            <div className="p-2.5 rounded-xl bg-[#FEF3C7] text-[12px] flex flex-col gap-1">
              {step.issue_headline && (
                <div className="font-bold text-[#0F172A] flex items-start gap-1.5">
                  <AlertTriangle className="w-3.5 h-3.5 text-[#D97706] shrink-0 mt-0.5" />
                  <span>{step.issue_headline}</span>
                </div>
              )}
              {step.impact_summary && <div className="text-[#475569]">{step.impact_summary}</div>}
              {step.scope_expansion && step.scope_expansion.proposed_add_paths.length > 0 && step.blocker_case === 'permission' && (
                <div className="text-[11px] font-mono text-[#2563EB] flex flex-col gap-0.5 mt-1">
                  {step.scope_expansion.proposed_add_paths.slice(0, 4).map((p) => (
                    <span key={p} className="break-words [overflow-wrap:anywhere] leading-snug">• {p}</span>
                  ))}
                </div>
              )}
            </div>
          )}

          {step.codex_explanation_vi && (
            <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[12px] text-[#0F172A]">
              <div className="font-bold text-[#2563EB] mb-0.5 flex items-center gap-1">
                <Sparkles className="w-3.5 h-3.5" />
                Giải thích từ {coordName}
              </div>
              {step.codex_explanation_vi}
            </div>
          )}

          {step.step_analysis && (
            <div
              className={`p-2.5 rounded-xl border text-[12px] ${
                step.step_analysis.status === 'error'
                  ? 'bg-[#FEF2F2] border-[#FECACA]'
                  : 'bg-[#EFF6FF] border-[#BFDBFE]'
              }`}
            >
              <div className="flex items-center justify-between gap-2 font-bold text-[#2563EB] mb-0.5">
                <span className="inline-flex items-center gap-1">
                  {step.step_analysis.status === 'loading' ? (
                    <Loader2 className="w-3.5 h-3.5 animate-spin" />
                  ) : (
                    <Wand2 className="w-3.5 h-3.5" />
                  )}
                  Phân tích bước · {step.step_analysis.agent_label || 'Helium/Hydrogen'}
                </span>
                <span className="text-[10px] text-[#64748B] font-normal">{step.step_analysis.updated_at_label}</span>
              </div>
              <div
                className={`text-[#0F172A] whitespace-pre-wrap ${
                  step.step_analysis.status !== 'loading' &&
                  step.step_analysis.analysis_vi.length > 400 &&
                  !expandAnalysis
                    ? 'relative shrink-0 max-h-[160px] overflow-hidden'
                    : 'shrink-0'
                }`}
              >
                {step.step_analysis.status === 'loading'
                  ? 'Đang phân tích ngữ cảnh bước bằng tác nhân nhẹ (chỉ đọc)...'
                  : step.step_analysis.analysis_vi}
                {step.step_analysis.status !== 'loading' &&
                  step.step_analysis.analysis_vi.length > 400 &&
                  !expandAnalysis && (
                    <div className="pointer-events-none absolute inset-x-0 bottom-0 h-10 bg-gradient-to-t from-[#EFF6FF] to-transparent" />
                  )}
              </div>
              {step.step_analysis.status !== 'loading' &&
                step.step_analysis.analysis_vi.length > 400 && (
                  <button
                    type="button"
                    onClick={() => setExpandAnalysis((v) => !v)}
                    className="mt-1 text-[11px] font-bold text-[#2563EB]"
                  >
                    {expandAnalysis ? 'Thu gọn phân tích ▴' : 'Xem đầy đủ phân tích ▾'}
                  </button>
                )}
            </div>
          )}

          {/* Contextual Blocker Action Deck */}
          {isScopeSavedReady && (
            <div className="flex flex-col gap-2">
              <BusyButton
                title="Chạy tiếp bước này"
                busyTitle="Đang chạy tiếp..."
                icon={<Play className="w-4 h-4" />}
                variant="primary"
                isBusy={store.isActionBusy(`sl_apr_${step.task_id}`)}
                disabled={!store.isConnectedToPc || actionBusy}
                fullWidth
                onClick={() =>
                  void store.dispatchCommand(`sl_apr_${step.task_id}`, 'streamlined_approve_continue', {
                    task_id: step.task_id,
                  })
                }
              />
              <div className="grid grid-cols-2 gap-2">
                <BusyButton
                  title="Điều chỉnh kế hoạch"
                  variant="outline"
                  disabled={!store.isConnectedToPc}
                  onClick={onOpenAdjust}
                />
                <BusyButton
                  title="Tạm dừng"
                  variant="amber"
                  isBusy={store.isActionBusy(`sl_pau_${step.task_id}`)}
                  disabled={!store.isConnectedToPc}
                  onClick={() =>
                    void store.dispatchCommand(`sl_pau_${step.task_id}`, 'streamlined_pause', {
                      task_id: step.task_id,
                    })
                  }
                />
              </div>
            </div>
          )}

          {!isScopeSavedReady && !step.counts_as_passed && step.blocker_case === 'permission' && (
            <div className="flex flex-col gap-2">
              {perms.length > 0 ? (
                <BusyButton
                  title={`Xem yêu cầu & Xử lý quyền (${perms.length})`}
                  icon={<ListChecks className="w-4 h-4" />}
                  variant="primary"
                  disabled={!store.isConnectedToPc}
                  fullWidth
                  onClick={onOpenPermissions}
                />
              ) : (
                <>
                  <BusyButton
                    title="Phê duyệt & Chạy tiếp"
                    icon={<ShieldCheck className="w-4 h-4" />}
                    variant="primary"
                    isBusy={store.isActionBusy(`sl_apr_${step.task_id}`)}
                    disabled={!store.isConnectedToPc || actionBusy}
                    fullWidth
                    onClick={() =>
                      void store.dispatchCommand(`sl_apr_${step.task_id}`, 'streamlined_approve_continue', {
                        task_id: step.task_id,
                      })
                    }
                  />
                  <BusyButton
                    title="Từ chối"
                    icon={<XCircle className="w-4 h-4" />}
                    variant="danger"
                    isBusy={store.isActionBusy(`sl_rej_${step.task_id}`)}
                    disabled={!store.isConnectedToPc}
                    fullWidth
                    onClick={() =>
                      void store.dispatchCommand(`sl_rej_${step.task_id}`, 'streamlined_decide_permission_items', {
                        task_id: step.task_id,
                        approve: false,
                      })
                    }
                  />
                </>
              )}
              <BusyButton
                title={`Nhờ ${coordName} giải thích`}
                icon={<Sparkles className="w-4 h-4" />}
                variant="outline"
                isBusy={store.isActionBusy(`sl_exp_${step.task_id}`)}
                disabled={!store.isConnectedToPc}
                fullWidth
                onClick={() =>
                  void store.dispatchCommand(`sl_exp_${step.task_id}`, 'streamlined_explain', {
                    task_id: step.task_id,
                  })
                }
              />
            </div>
          )}

          {!isScopeSavedReady && !step.counts_as_passed && step.blocker_case === 'permission_rejected' && (
            <div className="flex flex-col gap-2">
              {step.rejected_permission_summary && (
                <div className="text-[11.5px] font-semibold text-[#D97706] bg-[#FEF3C7] p-2 rounded-lg border border-[#FDE68A]">
                  Đã từ chối quyền: {step.rejected_permission_summary}
                </div>
              )}
              <BusyButton
                title="Bỏ qua bước này & Chạy bước tiếp theo"
                icon={<Forward className="w-4 h-4" />}
                variant="primary"
                isBusy={store.isActionBusy(`sl_force_${step.task_id}`)}
                disabled={!store.isConnectedToPc || actionBusy}
                fullWidth
                onClick={() =>
                  void store.dispatchCommand(`sl_force_${step.task_id}`, 'streamlined_force_pass', {
                    task_id: step.task_id,
                  })
                }
              />
              <div className="grid grid-cols-2 gap-2">
                <BusyButton
                  title="Điều chỉnh kế hoạch"
                  variant="outline"
                  disabled={!store.isConnectedToPc}
                  onClick={onOpenAdjust}
                />
                <BusyButton
                  title="Chạy lại phạm vi cũ"
                  variant="amber"
                  isBusy={store.isActionBusy(`sl_retry_nr_${step.task_id}`)}
                  disabled={!store.isConnectedToPc || actionBusy}
                  onClick={() =>
                    void store.dispatchCommand(`sl_retry_nr_${step.task_id}`, 'streamlined_retry_without_rejected', {
                      task_id: step.task_id,
                    })
                  }
                />
              </div>
            </div>
          )}

          {!isScopeSavedReady && !step.counts_as_passed && step.blocker_case === 'verification_failed' && (
            <div className="flex flex-col gap-2">
              <BusyButton
                title={`Nhờ ${coordName} đổi hướng & Chạy lại`}
                icon={<Sparkles className="w-4 h-4" />}
                variant="primary"
                isBusy={store.isActionBusy(`sl_chg_${step.task_id}`)}
                disabled={!store.isConnectedToPc || actionBusy}
                fullWidth
                onClick={() =>
                  void store.dispatchCommand(`sl_chg_${step.task_id}`, 'streamlined_change_approach', {
                    task_id: step.task_id,
                  })
                }
              />
              <BusyButton
                title="Chốt đạt bước này & Qua bước tiếp"
                icon={<CheckCircle2 className="w-4 h-4" />}
                variant="emerald"
                isBusy={store.isActionBusy(`sl_force_${step.task_id}`)}
                disabled={!store.isConnectedToPc || actionBusy}
                fullWidth
                onClick={() =>
                  void store.dispatchCommand(`sl_force_${step.task_id}`, 'streamlined_force_pass', {
                    task_id: step.task_id,
                  })
                }
              />
              <div className="grid grid-cols-2 gap-2">
                <BusyButton title="Điều chỉnh KH" variant="outline" disabled={!store.isConnectedToPc} onClick={onOpenAdjust} />
                <BusyButton
                  title="Tạm dừng"
                  variant="amber"
                  isBusy={store.isActionBusy(`sl_pau_${step.task_id}`)}
                  disabled={!store.isConnectedToPc}
                  onClick={() =>
                    void store.dispatchCommand(`sl_pau_${step.task_id}`, 'streamlined_pause', {
                      task_id: step.task_id,
                    })
                  }
                />
              </div>
            </div>
          )}

          {!isScopeSavedReady && !step.counts_as_passed && step.blocker_case === 'condition_blocked' && (
            <div className="flex flex-col gap-2">
              <BusyButton
                title="Kiểm tra lại điều kiện & Tiếp tục"
                variant="primary"
                isBusy={store.isActionBusy(`sl_chk_${step.task_id}`)}
                disabled={!store.isConnectedToPc}
                fullWidth
                onClick={() =>
                  void store.dispatchCommand(`sl_chk_${step.task_id}`, 'streamlined_recheck_condition', {
                    task_id: step.task_id,
                  })
                }
              />
              <div className="grid grid-cols-2 gap-2">
                <BusyButton
                  title="Điều chỉnh kế hoạch"
                  variant="outline"
                  isBusy={false}
                  disabled={!store.isConnectedToPc}
                  onClick={() => onOpenAdjust()}
                />
                <BusyButton
                  title="Tạm dừng"
                  variant="amber"
                  isBusy={store.isActionBusy(`sl_pau_${step.task_id}`)}
                  disabled={!store.isConnectedToPc}
                  onClick={() =>
                    void store.dispatchCommand(`sl_pau_${step.task_id}`, 'streamlined_pause', {
                      task_id: step.task_id,
                    })
                  }
                />
              </div>
            </div>
          )}

          {!isScopeSavedReady && !step.counts_as_passed && step.blocker_case === 'disconnected' && (
            <div className="grid grid-cols-2 gap-2">
              <BusyButton
                title="Kết nối lại & Chạy tiếp"
                variant="primary"
                isBusy={store.isActionBusy(`sl_rec_${step.task_id}`)}
                disabled={!store.isConnectedToPc}
                onClick={() =>
                  void store.dispatchCommand(`sl_rec_${step.task_id}`, 'streamlined_reconnect_continue', {
                    task_id: step.task_id,
                  })
                }
              />
              <BusyButton
                title="Tạm dừng"
                variant="amber"
                isBusy={store.isActionBusy(`sl_pau_${step.task_id}`)}
                disabled={!store.isConnectedToPc}
                onClick={() =>
                  void store.dispatchCommand(`sl_pau_${step.task_id}`, 'streamlined_pause', {
                    task_id: step.task_id,
                  })
                }
              />
            </div>
          )}

          {!isScopeSavedReady && !step.counts_as_passed && !step.blocker_case && step.can_start_step && (
            <BusyButton
              title="Bắt đầu bước này"
              icon={<Play className="w-4 h-4" />}
              variant="primary"
              isBusy={store.isActionBusy(`sl_start_${step.task_id}`)}
              disabled={!store.isConnectedToPc || actionBusy}
              fullWidth
              onClick={() =>
                void store.dispatchCommand(`sl_start_${step.task_id}`, 'streamlined_start_step', {
                  task_id: step.task_id,
                })
              }
            />
          )}

          {/* Forward Replan Proposal */}
          {step.forward_replan && (
            <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] flex flex-col gap-2">
              <div className="text-[12.5px] font-bold text-[#2563EB]">
                Đề xuất điều chỉnh từ Bước {step.forward_replan.from_step_number} ({step.forward_replan.old_total_steps} → {step.forward_replan.new_total_steps} bước)
              </div>
              {step.forward_replan.locked_completed_steps.length > 0 && (
                <div className="text-[11px] font-semibold text-[#16A34A]">
                  Giữ nguyên bước đã xong: {step.forward_replan.locked_completed_steps.join(', ')}
                </div>
              )}
              <div className="text-[11.5px] text-[#475569]">{step.forward_replan.reason_vi}</div>
              {step.forward_replan.proposed_tail_steps.map((ts) => (
                <div key={ts.step_number} className="p-2 rounded-lg bg-white border border-[#E2E8F0] text-[12px]">
                  <b>Bước {ts.step_number}:</b> {ts.title}
                </div>
              ))}
              <div className="grid grid-cols-2 gap-2">
                <BusyButton
                  title="Áp dụng"
                  variant="primary"
                  isBusy={store.isActionBusy(`sl_arp_${step.task_id}`)}
                  disabled={!store.isConnectedToPc}
                  onClick={() =>
                    void store.dispatchCommand(`sl_arp_${step.task_id}`, 'streamlined_apply_replan', {
                      task_id: step.task_id,
                      auto_start: false,
                    })
                  }
                />
                <BusyButton
                  title="Hủy"
                  variant="outline"
                  isBusy={store.isActionBusy(`sl_drp_${step.task_id}`)}
                  disabled={!store.isConnectedToPc}
                  onClick={() =>
                    void store.dispatchCommand(`sl_drp_${step.task_id}`, 'streamlined_dismiss_replan', {
                      task_id: step.task_id,
                    })
                  }
                />
              </div>
            </div>
          )}

          {/* Carbon Step Attachments */}
          {step.attachments.length > 0 && (
            <div className="p-2.5 rounded-xl bg-[#F8FAFC] border border-[#E2E8F0] flex flex-col gap-2">
              <div className="text-[12px] font-bold text-[#0F172A] flex items-center gap-1.5">
                <Paperclip className="w-3.5 h-3.5 text-[#2563EB]" />
                Kết quả chạy thử &amp; Tệp từ Carbon ({step.attachments.length})
              </div>
              {step.attachments.map((att, i) => (
                <StepAttachmentRow
                  key={att.attachment_id || `${att.file_name}-${i}`}
                  att={att}
                  onPreview={() => onPreviewAtt(att)}
                />
              ))}
            </div>
          )}

          {/* Luna Commit & .gitignore Card */}
          {step.commit_suggestion && (() => {
            const cs = step.commit_suggestion;
            const hasJunk = cs.excluded_junk_count > 0 || (cs.suggested_ignore_rules?.length ?? 0) > 0;
            const hasError = Boolean(cs.commit_error);
            const alreadyStaged = new Set(cs.already_staged_files ?? []);
            const deletedFiles = new Set(cs.deleted_files ?? []);
            return (
              <div
                className="p-3 rounded-xl border flex flex-col gap-2"
                style={{
                  backgroundColor: cs.committed_hash ? '#F0FDF4' : hasError ? '#FEF2F2' : '#EFF6FF',
                  borderColor: cs.committed_hash ? '#BBF7D0' : hasError ? '#FECACA' : '#BFDBFE',
                }}
              >
                {cs.committed_hash ? (
                  <div className="text-[12px] font-bold text-[#16A34A] flex items-center gap-1.5">
                    <CheckCircle2 className="w-4 h-4 shrink-0" />
                    <span>
                      Đã lưu code cục bộ: <code className="font-mono">{cs.committed_hash.slice(0, 8)}</code>
                    </span>
                  </div>
                ) : (
                  <>
                    <div className="flex items-start justify-between gap-2">
                      <div className="text-[12.5px] font-bold text-[#1E3A8A] leading-snug min-w-0 flex-1">
                        {hasJunk && cs.designated_files.length === 0
                          ? `Phát hiện ${cs.excluded_junk_count} mục rác build/cache chưa vào .gitignore`
                          : `Gợi ý lưu code · ${cs.scope_label || step.task_id}`}
                      </div>
                      {!cs.luna_available && (
                        <StatusPill text="Luna tạm nghỉ" tone="amber" showDot={false} className="shrink-0" />
                      )}
                    </div>

                    {hasError && (
                      <div className="text-[11.5px] text-[#DC2626] bg-white p-2.5 rounded-lg border border-[#FECACA] flex flex-col gap-1.5">
                        <div className="break-words leading-snug">{cs.commit_error}</div>
                        <button
                          type="button"
                          onClick={() =>
                            store.copyText(cs.commit_error, 'Đã chép nội dung lỗi commit.', `cmt_err_${step.task_id}`)
                          }
                          className="self-start inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-[#FEF2F2] border border-[#FECACA] text-[10.5px] font-bold text-[#DC2626]"
                        >
                          <Copy className="w-3 h-3" />
                          {store.copiedKey === `cmt_err_${step.task_id}` ? 'Đã chép' : 'Chép lỗi'}
                        </button>
                      </div>
                    )}

                    {hasJunk && (
                      <div className="p-2.5 rounded-xl bg-[#FEF3C7]/85 border border-[#FDE68A] flex flex-col gap-2">
                        <div className="text-[11.5px] text-[#92400E] leading-snug">
                          Đã tự loại trừ <b>{cs.excluded_junk_count || cs.suggested_ignore_rules.length}</b> tệp rác build/cache khỏi commit để giữ kho Git sạch sẽ.
                        </div>
                        <BusyButton
                          title="Đưa rác build/cache vào .gitignore"
                          icon={<EyeOff className="w-4 h-4" />}
                          variant="amber"
                          isBusy={store.isActionBusy(`sl_gi_${step.task_id}`)}
                          disabled={!store.isConnectedToPc}
                          fullWidth
                          onClick={() =>
                            void store.dispatchCommand(`sl_gi_${step.task_id}`, 'streamlined_apply_gitignore', {
                              task_id: step.task_id,
                            })
                          }
                        />
                      </div>
                    )}

                    {cs.designated_files.length > 0 && (
                      <>
                        <div className="flex flex-col gap-1 text-[11px] font-mono text-[#334155]">
                          {cs.designated_files.slice(0, 6).map((f) => (
                            <div key={f} className="break-words [overflow-wrap:anywhere] leading-snug">
                              • {f}
                              {alreadyStaged.has(f) && (
                                <span className="ml-1.5 font-sans text-[10px] font-bold text-[#15803D]">
                                  (đã sẵn trong staged)
                                </span>
                              )}
                              {deletedFiles.has(f) && (
                                <span className="ml-1.5 font-sans text-[10px] font-bold text-[#D97706]">
                                  (xóa tệp · .bridge/trash)
                                </span>
                              )}
                            </div>
                          ))}
                          {cs.designated_files.length > 6 && (
                            <span className="text-[#64748B] font-sans">
                              + {cs.designated_files.length - 6} tệp chỉ định khác
                            </span>
                          )}
                        </div>
                        <textarea
                          rows={2}
                          value={commitMsg}
                          onChange={(e) => setCommitMsg(e.target.value)}
                          placeholder="Nội dung commit..."
                          className="w-full rounded-xl border border-[#CBD5E1] px-3 py-2 text-[12px] leading-snug bg-white resize-none focus:outline-none focus:border-[#2563EB]"
                        />
                      </>
                    )}

                    <div className="flex items-center gap-2">
                      {cs.designated_files.length > 0 && (
                        <BusyButton
                          title="Lưu code (Luna Commit)"
                          icon={<CheckCircle2 className="w-4 h-4" />}
                          variant="emerald"
                          isBusy={store.isActionBusy(`sl_cmt_${step.task_id}`)}
                          disabled={!store.isConnectedToPc || !cs.luna_available}
                          className="flex-1"
                          onClick={() =>
                            void store.dispatchCommand(`sl_cmt_${step.task_id}`, 'streamlined_luna_commit', {
                              task_id: step.task_id,
                              commit_message: commitMsg.trim(),
                            })
                          }
                        />
                      )}
                      <BusyButton
                        title="Để sau"
                        variant="outline"
                        isBusy={store.isActionBusy(`sl_dc_${step.task_id}`)}
                        disabled={!store.isConnectedToPc}
                        className={cs.designated_files.length > 0 ? 'shrink-0 px-4' : 'flex-1'}
                        onClick={() =>
                          void store.dispatchCommand(`sl_dc_${step.task_id}`, 'streamlined_dismiss_commit', {
                            task_id: step.task_id,
                          })
                        }
                      />
                    </div>
                  </>
                )}
              </div>
            );
          })()}

          {/* Card Footer — responsive wrapping pills so labels never collide on narrow iPhone viewports */}
          <div
            data-testid={`step-footer-${step.task_id}`}
            className="flex flex-wrap items-center justify-between gap-1.5 pt-2 border-t border-[#F1F5F9]"
          >
            <div className="flex flex-wrap items-center gap-1.5">
              <button
                type="button"
                onClick={onOpenDetail}
                className="inline-flex items-center gap-0.5 px-2.5 py-1 rounded-full bg-[#F8FAFC] border border-[#E2E8F0] text-[11.5px] font-bold text-[#2563EB] whitespace-nowrap shrink-0 active:bg-[#EFF6FF]"
              >
                Báo cáo & tệp ({step.target_paths.length}) ›
              </button>
              <button
                type="button"
                disabled={isAnalyzingStep || !store.isConnectedToPc}
                onClick={() =>
                  void store.dispatchCommand(`an_step_${step.task_id}`, 'streamlined_analyze_step', {
                    task_id: step.task_id,
                  })
                }
                className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-[#EFF6FF] border border-[#BFDBFE] text-[#2563EB] text-[11px] font-semibold whitespace-nowrap shrink-0 disabled:opacity-50 active:bg-[#DBEAFE]"
              >
                {isAnalyzingStep ? <Loader2 className="w-3 h-3 animate-spin shrink-0" /> : <Wand2 className="w-3 h-3 shrink-0" />}
                {isAnalyzingStep ? 'Đang phân tích...' : 'Phân tích bước'}
              </button>
            </div>
            {step.turns.length > 0 && (
              <button
                type="button"
                onClick={() => setShowTurns((v) => !v)}
                className="inline-flex items-center gap-0.5 px-2.5 py-1 rounded-full bg-[#F8FAFC] border border-[#E2E8F0] text-[11.5px] font-semibold text-[#475569] whitespace-nowrap shrink-0 ml-auto active:bg-[#F1F5F9]"
              >
                {showTurns ? 'Ẩn lịch sử' : `Lịch sử (${step.turns.length})`}
                {showTurns ? <ChevronUp className="w-3.5 h-3.5 shrink-0" /> : <ChevronDown className="w-3.5 h-3.5 shrink-0" />}
              </button>
            )}
          </div>

          {showTurns && (
            <div className="flex flex-col gap-1.5">
              {[...step.turns].reverse().map((turn) => (
                <TurnHistoryRowCard key={turn.turn_id} turn={turn} onClick={() => onSelectTurn(turn)} />
              ))}
            </div>
          )}
        </BridgeCard>
      </div>
    </div>
  );
};

const TurnHistoryRowCard: React.FC<{
  turn: MobileWorkflowTurnDto;
  onClick: () => void;
}> = ({ turn, onClick }) => {
  const tc = toneColors(turn.outcome_tone);
  return (
    <button
      type="button"
      onClick={onClick}
      className="tap-scale w-full text-left p-2.5 rounded-xl border bg-white flex flex-col gap-1 active:bg-[#F8FAFC]"
      style={{ borderColor: tc.border }}
    >
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2 min-w-0 flex-1">
          <span className="w-2 h-2 rounded-full shrink-0" style={{ backgroundColor: tc.fg }} />
          <span className="text-[12.5px] font-bold text-[#0F172A] truncate">
            {turn.time_label} · {turn.action_label}
          </span>
        </div>
        <StatusPill text={turn.outcome_label} tone={turn.outcome_tone} className="shrink-0" />
      </div>
      <div className="pl-4 text-[11.5px] text-[#475569] line-clamp-2 leading-snug">
        {turn.headline || turn.summary_line || `${turn.slot_name} · Lần chạy #${turn.attempt_index}`}
      </div>
    </button>
  );
};

const StepAttachmentRow: React.FC<{
  att: MobileStepAttachmentDto;
  onPreview: () => void;
}> = ({ att, onPreview }) => {
  const store = useBridgeStore();
  const [thumbUrl, setThumbUrl] = useState<string>('');
  const [sharing, setSharing] = useState(false);

  useEffect(() => {
    if (att.media_kind !== 'image') return;
    let active = true;
    void store.fetchAttachmentBlob(att).then((res) => {
      if (active && res) setThumbUrl(res.url);
    });
    return () => {
      active = false;
    };
  }, [att, store]);

  const handleQuickShare = async (e: React.MouseEvent) => {
    e.stopPropagation();
    setSharing(true);
    try {
      const res = await store.fetchAttachmentBlob(att);
      if (!res) {
        store.showToast('Không thể tải tệp từ PC.', 'red');
        return;
      }
      try {
        const file = new File([res.blob], att.file_name, { type: att.mime_type });
        if (navigator.canShare && navigator.canShare({ files: [file] })) {
          await navigator.share({ files: [file], title: att.file_name });
          return;
        }
      } catch {
        // fallback to download
      }
      const a = document.createElement('a');
      a.href = res.url;
      a.download = att.file_name;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
    } finally {
      setSharing(false);
    }
  };

  const actionLabel = att.media_kind === 'audio' ? 'Nghe' : att.media_kind === 'video' ? 'Phát' : 'Xem';

  return (
    <div className="rounded-xl bg-white border border-[#E2E8F0] p-2.5 flex flex-col gap-2">
      {att.media_kind === 'image' && thumbUrl && (
        <button type="button" onClick={onPreview} className="w-full block">
          <img
            src={thumbUrl}
            alt={att.file_name}
            className="w-full max-h-[190px] object-contain rounded-lg bg-[#F8FAFC] border border-[#E2E8F0]"
          />
        </button>
      )}
      <div className="flex items-center gap-2">
        {att.media_kind === 'image' ? (
          <FileImage className="w-4 h-4 text-[#2563EB] shrink-0" />
        ) : att.media_kind === 'audio' ? (
          <FileAudio className="w-4 h-4 text-[#7C3AED] shrink-0" />
        ) : att.media_kind === 'video' ? (
          <FileVideo className="w-4 h-4 text-[#D97706] shrink-0" />
        ) : (
          <FileText className="w-4 h-4 text-[#475569] shrink-0" />
        )}
        <div className="min-w-0 flex-1">
          <div className="text-[12px] font-bold text-[#0F172A] truncate">{att.file_name}</div>
          <div className="text-[10.5px] text-[#64748B]">{att.size_label || att.mime_type}</div>
        </div>
        <button
          type="button"
          onClick={onPreview}
          className="px-3 py-1 rounded-full bg-[#2563EB] text-white text-[11px] font-bold shrink-0"
        >
          {actionLabel}
        </button>
        <button
          type="button"
          disabled={sharing}
          onClick={(e) => void handleQuickShare(e)}
          aria-label={`Chia sẻ hoặc tải ${att.file_name}`}
          className="w-7 h-7 rounded-full bg-[#EFF6FF] border border-[#BFDBFE] text-[#2563EB] flex items-center justify-center shrink-0"
        >
          {sharing ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <Share2 className="w-3.5 h-3.5" />}
        </button>
      </div>
    </div>
  );
};

function permissionKindLabel(kind: string): string {
  switch (kind) {
    case 'scope_file':
      return 'Thêm tệp vào phạm vi';
    case 'file_delete':
      return 'Xóa tệp (có sao lưu)';
    case 'command':
      return 'Chạy lệnh';
    default:
      return 'Quyền công cụ';
  }
}

const PermissionChecklistSheet: React.FC<{ step: MobileOriginalStepDto; onClose: () => void }> = ({
  step,
  onClose,
}) => {
  const store = useBridgeStore();
  const coordName =
    (store.state.settings.coordinator_agent ?? 'codex').toLowerCase() === 'carbon'
      ? 'Carbon'
      : 'Codex';
  const liveStep = store.state.workflows.original_steps.find((s) => s.task_id === step.task_id) ?? step;
  const items = liveStep.pending_permission_items ?? [];
  const [selected, setSelected] = useState<Record<string, boolean>>(() => {
    const map: Record<string, boolean> = {};
    for (const i of items) map[i.item_id] = i.selected_by_default;
    return map;
  });
  const [expandedReasons, setExpandedReasons] = useState<Record<string, boolean>>({});
  const selectedCount = items.filter((i) => selected[i.item_id]).length;
  const allSelected = items.length > 0 && selectedCount === items.length;
  const isBusy =
    store.isActionBusy(`perm_dec_${step.task_id}`) || store.isActionBusy(`sl_apr_${step.task_id}`);

  const toggleAll = () => {
    const nextVal = !allSelected;
    const map: Record<string, boolean> = {};
    for (const i of items) map[i.item_id] = nextVal;
    setSelected(map);
  };

  const decide = (approve: boolean) => {
    const paths = items.filter((i) => selected[i.item_id] && i.kind !== 'command').map((i) => i.title);
    const cmds = items.filter((i) => selected[i.item_id] && i.kind === 'command').map((i) => i.title);
    void store.dispatchCommand(
      `perm_dec_${step.task_id}`,
      'streamlined_decide_permission_items',
      {
        task_id: step.task_id,
        approve,
        selected_paths: approve ? paths : [],
        selected_commands: approve ? cmds : [],
      },
      {
        suppressErrorToast: approve ? (err) => err.includes('HG-06') : false,
        onResponse: () => onClose(),
        onError: (err) => {
          if (approve && err.includes('HG-06')) {
            onClose();
            if (err.includes('đã được lưu')) {
              void store.dispatchCommand(`sl_apr_${step.task_id}`, 'streamlined_approve_continue', {
                task_id: step.task_id,
              });
            }
          }
        },
      },
    );
  };

  return (
    <BottomSheet
      open
      title="Yêu cầu quyền đang chờ"
      subtitle={`Bước ${step.step_number}: ${step.title}`}
      onClose={onClose}
      footer={
        <div className="grid grid-cols-2 gap-2">
          <BusyButton
            title="Từ chối"
            variant="danger"
            isBusy={isBusy}
            onClick={() => decide(false)}
          />
          <BusyButton
            title={
              items.length > 1 ? `Cho phép (${selectedCount})` : 'Cho phép & Chạy tiếp'
            }
            busyTitle="Đang áp dụng..."
            variant="primary"
            isBusy={isBusy}
            disabled={items.length > 0 && selectedCount === 0}
            onClick={() => decide(true)}
          />
        </div>
      }
    >
      {liveStep.issue_headline && (
        <div className="p-2.5 rounded-xl bg-[#FEF3C7] border border-[#FDE68A] text-[12px] flex flex-col gap-1">
          <div className="font-bold text-[#92400E] flex items-start gap-1.5">
            <AlertTriangle className="w-3.5 h-3.5 text-[#D97706] shrink-0 mt-0.5" />
            <span>{liveStep.issue_headline}</span>
          </div>
          {liveStep.impact_summary && (
            <div className="text-[#78350F] leading-snug">{liveStep.impact_summary}</div>
          )}
        </div>
      )}

      {liveStep.codex_explanation_vi && (
        <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[12px] text-[#0F172A]">
          <div className="font-bold text-[#2563EB] mb-0.5 flex items-center gap-1">
            <Sparkles className="w-3.5 h-3.5" />
            Giải thích từ {coordName}
          </div>
          <div className="whitespace-pre-wrap leading-relaxed">{liveStep.codex_explanation_vi}</div>
        </div>
      )}

      <BusyButton
        title={`Nhờ ${coordName} giải thích`}
        icon={<Sparkles className="w-4 h-4" />}
        variant="outline"
        isBusy={store.isActionBusy(`sl_exp_${liveStep.task_id}`)}
        disabled={!store.isConnectedToPc}
        fullWidth
        onClick={() =>
          void store.dispatchCommand(`sl_exp_${liveStep.task_id}`, 'streamlined_explain', {
            task_id: liveStep.task_id,
          })
        }
      />

      {items.length > 0 && (
        <div className="flex items-center justify-between gap-2 text-[12px] text-[#475569]">
          <span className="leading-snug">
            Chọn đúng mục bạn muốn cho phép rồi bấm <b>Cho phép &amp; Chạy tiếp</b>.
          </span>
          {items.length > 1 && (
            <button
              type="button"
              onClick={toggleAll}
              className="text-[11.5px] font-bold text-[#2563EB] whitespace-nowrap shrink-0"
            >
              {allSelected ? 'Bỏ chọn tất cả' : 'Chọn tất cả'}
            </button>
          )}
        </div>
      )}

      {items.length === 0 ? (
        <div className="text-[13px] text-[#64748B]">Không có mục quyền cụ thể.</div>
      ) : (
        items.map((item) => {
          const checked = Boolean(selected[item.item_id]);
          const reasonLong = (item.reason_vi || '').length > 160;
          const reasonOpen = Boolean(expandedReasons[item.item_id]);
          return (
            <div
              key={item.item_id}
              onClick={() => setSelected((prev) => ({ ...prev, [item.item_id]: !prev[item.item_id] }))}
              className={`cursor-pointer w-full text-left p-3 rounded-xl border flex items-start gap-2.5 transition-colors ${
                checked ? 'bg-[#EFF6FF] border-[#2563EB]' : 'bg-white border-[#E2E8F0]'
              }`}
            >
              <div
                className={`w-5 h-5 rounded-md border flex items-center justify-center shrink-0 mt-0.5 ${
                  checked ? 'bg-[#2563EB] border-[#2563EB] text-white' : 'bg-white border-[#CBD5E1]'
                }`}
              >
                {checked && <Check className="w-3.5 h-3.5" strokeWidth={3} />}
              </div>
              <div className="min-w-0 flex-1 flex flex-col gap-1">
                <div className="flex flex-wrap items-center gap-1.5">
                  <span className="text-[10px] font-bold px-2 py-0.5 rounded-full bg-white border border-[#CBD5E1] text-[#334155]">
                    {permissionKindLabel(item.kind)}
                  </span>
                  {item.actor_label && (
                    <span className="text-[10.5px] font-semibold text-[#64748B] truncate">
                      {item.actor_label}
                    </span>
                  )}
                </div>
                <div className="text-[12.5px] font-mono font-bold text-[#0F172A] break-words [overflow-wrap:anywhere] leading-snug">
                  {item.title}
                </div>
                {item.reason_vi && (
                  <div className="text-[11.5px] text-[#475569] leading-relaxed">
                    <span className={reasonLong && !reasonOpen ? 'line-clamp-3' : 'whitespace-pre-wrap'}>
                      {item.reason_vi}
                    </span>
                    {reasonLong && (
                      <button
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          setExpandedReasons((prev) => ({ ...prev, [item.item_id]: !prev[item.item_id] }));
                        }}
                        className="block mt-1 text-[11px] font-bold text-[#2563EB]"
                      >
                        {reasonOpen ? 'Thu gọn ▴' : 'Xem thêm lý do ▾'}
                      </button>
                    )}
                  </div>
                )}
              </div>
            </div>
          );
        })
      )}
    </BottomSheet>
  );
};

const PlanAdjustmentSheet: React.FC<{ anchorTaskId: string; onClose: () => void }> = ({
  anchorTaskId,
  onClose,
}) => {
  const store = useBridgeStore();
  const coordName =
    (store.state.settings.coordinator_agent ?? 'codex').toLowerCase() === 'carbon'
      ? 'Carbon'
      : 'Codex';
  const [reqText, setReqText] = useState('');
  const lockedSteps = store.state.workflows.original_steps.filter((s) => s.counts_as_passed);

  return (
    <BottomSheet
      open
      title="Điều chỉnh kế hoạch tại chỗ"
      subtitle="Giữ nguyên toàn bộ bước đã hoàn thành trước điểm neo"
      onClose={onClose}
      footer={
        <BusyButton
          title={`Nhờ ${coordName} lập lộ trình điều chỉnh`}
          icon={<Sparkles className="w-4 h-4" />}
          variant="primary"
          isBusy={store.isActionBusy(`adj_plan_${anchorTaskId}`)}
          disabled={!store.isConnectedToPc}
          fullWidth
          onClick={() =>
            void store.dispatchCommand(
              `adj_plan_${anchorTaskId}`,
              'streamlined_request_plan_adjustment',
              { task_id: anchorTaskId, user_request: reqText.trim() },
              { onResponse: () => onClose() },
            )
          }
        />
      }
    >
      {lockedSteps.length > 0 && (
        <BridgeCard bg="#F0FDF4" border="#BBF7D0">
          <div className="text-[12px] font-bold text-[#15803D]">
            Các bước đã đạt — khóa cứng 100%, giữ nguyên trong quy trình này:
          </div>
          <div className="flex flex-col gap-1">
            {lockedSteps.map((s) => (
              <div key={s.task_id} className="flex items-start gap-1.5 text-[12px] text-[#0F172A]">
                <CheckCircle2 className="w-3.5 h-3.5 text-[#16A34A] shrink-0 mt-0.5" />
                <span>
                  <b>Bước {s.step_number}:</b> {s.title}
                </span>
              </div>
            ))}
          </div>
        </BridgeCard>
      )}
      <div className="text-[12.5px] text-[#475569] leading-snug">
        Để trống nếu muốn {coordName} tự phân tích điểm chặn, các lượt đã chạy và quyền bị từ chối từ bước{' '}
        <b>{anchorTaskId}</b> để đề xuất lộ trình mới. Hoặc nhập yêu cầu cụ thể bên dưới:
      </div>
      <textarea
        value={reqText}
        onChange={(e) => setReqText(e.target.value)}
        rows={4}
        placeholder="Tùy chọn: Ví dụ bỏ qua tệp cấu hình cũ, tách bước kiểm thử thành 2 bước nhỏ hơn..."
        className="w-full rounded-xl border border-[#CBD5E1] bg-white p-3 text-[13.5px] focus:outline-none focus:border-[#2563EB]"
      />
    </BottomSheet>
  );
};

const TurnReportSheet: React.FC<{
  step: MobileOriginalStepDto;
  initialTurn: MobileWorkflowTurnDto;
  onClose: () => void;
}> = ({ step, initialTurn, onClose }) => {
  const store = useBridgeStore();
  const [showVi, setShowVi] = useState(true);
  const [showTech, setShowTech] = useState(false);
  const [reportCollapsed, setReportCollapsed] = useState(false);
  const [loadedPrompt, setLoadedPrompt] = useState<string>('');
  const [loadingPrompt, setLoadingPrompt] = useState(false);

  const liveStep = store.state.workflows.original_steps.find((s) => s.task_id === step.task_id) ?? step;
  const turn = liveStep.turns.find((t) => t.turn_id === initialTurn.turn_id) ?? initialTurn;
  const full = store.expandedTurnReports[turn.turn_id];
  const rawReport = full?.report || turn.report_text;
  const viReport = full?.translatedVi || turn.translated_report_vi || '';
  const promptText = loadedPrompt || full?.prompt || turn.prompt_text || '';
  const displayReport = showVi && viReport ? viReport : rawReport;
  const isTruncated = (Boolean(turn.report_truncated) || rawReport.includes('[… Đã rút gọn')) && !full;
  const isLongReport = isTruncated || Boolean(full) || displayReport.length > 900;
  const analyzing = turn.turn_analysis?.status === 'loading' || store.isActionBusy(`an_turn_${turn.turn_id}`);

  const handleLoadFullPromptAndCopy = () => {
    if (turn.prompt_truncated && !loadedPrompt && turn.operation_id) {
      setLoadingPrompt(true);
      void store.dispatchCommand(
        `pr_full_${turn.operation_id}`,
        'read_artifact_detail',
        { artifact_id: `prompt:${turn.operation_id}` },
        {
          suppressErrorToast: true,
          onResponse: (resp) => {
            setLoadingPrompt(false);
            const fullP = resp.artifact_content_md || promptText;
            if (resp.artifact_content_md) setLoadedPrompt(resp.artifact_content_md);
            if (fullP) store.copyText(fullP, 'Đã chép prompt kỹ thuật.', `cp_pr_${turn.turn_id}`);
          },
          onError: () => {
            setLoadingPrompt(false);
            if (promptText) store.copyText(promptText, 'Đã chép prompt kỹ thuật.', `cp_pr_${turn.turn_id}`);
          },
        },
      );
      return;
    }
    if (promptText) store.copyText(promptText, 'Đã chép prompt kỹ thuật.', `cp_pr_${turn.turn_id}`);
  };

  return (
    <BottomSheet
      open
      title={turn.action_label}
      subtitle={`Bước ${step.step_number}: ${step.title}`}
      onClose={onClose}
    >
      <BridgeCard>
        <div className="flex items-start justify-between gap-2">
          <div className="min-w-0 flex-1">
            <div className="text-[11px] font-bold text-[#64748B]">
              Bước {step.step_number}: {step.title}
            </div>
            <div className="text-[16px] font-bold text-[#0F172A] leading-snug mt-0.5">
              {turn.action_label}
            </div>
          </div>
          <StatusPill text={turn.outcome_label} tone={turn.outcome_tone} className="shrink-0" />
        </div>
        <div className="border-t border-[#F1F5F9] pt-2 flex flex-col gap-1.5 text-[12px]">
          <div className="flex items-center justify-between gap-2">
            <span className="text-[#64748B]">Đặc vụ thực hiện:</span>
            <SlotIdentityChip slotId={turn.slot_id} label={turn.slot_name} compact />
          </div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-[#64748B]">Thời gian:</span>
            <span className="font-semibold text-[#0F172A] text-right break-words">
              Thực thi: {turn.started_time_label || turn.time_label}
              {turn.ended_time_label ? ` · Kết quả: ${turn.ended_time_label}` : ''}
            </span>
          </div>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-[#64748B]">Mã lượt:</span>
            <span className="font-mono text-[11px] font-semibold text-[#334155] break-all">
              {turn.operation_id} · Lần chạy #{turn.attempt_index}
            </span>
          </div>
        </div>
        <BusyButton
          title="Phân tích lượt này (Helium/Hydrogen)"
          icon={<Wand2 className="w-4 h-4" />}
          variant="outline"
          isBusy={analyzing}
          disabled={!store.isConnectedToPc}
          fullWidth
          onClick={() =>
            void store.dispatchCommand(`an_turn_${turn.turn_id}`, 'streamlined_analyze_turn', {
              task_id: turn.task_id,
              turn_id: turn.turn_id,
            })
          }
        />
        {turn.turn_analysis && (
          <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[12px] text-[#0F172A]">
            <div className="font-bold text-[#2563EB] mb-0.5">
              Phân tích · {turn.turn_analysis.agent_label || 'Helium/Hydrogen'}
            </div>
            <div className="whitespace-pre-wrap leading-relaxed">
              {turn.turn_analysis.status === 'loading' ? 'Đang phân tích...' : turn.turn_analysis.analysis_vi}
            </div>
          </div>
        )}
      </BridgeCard>

      <BridgeCard>
        <div className="flex items-center justify-between gap-2 flex-wrap">
          <div className="text-[13.5px] font-bold text-[#0F172A]">Báo cáo của lượt này</div>
          {turn.has_report && rawReport && (
            <div className="flex items-center gap-1.5">
              <button
                type="button"
                onClick={() => {
                  if (viReport) setShowVi((v) => !v);
                  else if (turn.evidence_key) {
                    setShowVi(true);
                    void store.dispatchCommand(`tr_turn_${turn.turn_id}`, 'translate_text', {
                      source_key: turn.evidence_key,
                      text: rawReport,
                    });
                  }
                }}
                className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-[#EFF6FF] border border-[#BFDBFE] text-[11px] font-bold text-[#2563EB]"
              >
                <Globe className="w-3 h-3" />
                {turn.is_translating ? 'Đang dịch...' : viReport && showVi ? 'Xem gốc' : 'Dịch TV'}
              </button>
              <button
                type="button"
                onClick={() => store.copyText(displayReport, 'Đã chép báo cáo lượt chạy.', `cp_rep_${turn.turn_id}`)}
                className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-[#F1F5F9] border border-[#CBD5E1] text-[11px] font-bold text-[#0F172A]"
              >
                {store.copiedKey === `cp_rep_${turn.turn_id}` ? (
                  <Check className="w-3 h-3 text-[#16A34A]" />
                ) : (
                  <Copy className="w-3 h-3 text-[#475569]" />
                )}
                {store.copiedKey === `cp_rep_${turn.turn_id}` ? 'Đã chép' : 'Chép'}
              </button>
            </div>
          )}
        </div>
        {turn.has_report ? (
          <div className={reportCollapsed ? 'relative shrink-0 max-h-[200px] overflow-hidden' : 'shrink-0'}>
            <MarkdownView content={displayReport} onCopy={(t) => store.copyText(t)} />
            {reportCollapsed && (
              <div className="pointer-events-none absolute inset-x-0 bottom-0 h-12 bg-gradient-to-t from-white via-white/85 to-transparent" />
            )}
          </div>
        ) : (
          <div className="text-[12.5px] text-[#D97706] bg-[#FEF3C7] p-2.5 rounded-xl">
            {turn.missing_report_note || 'Không có báo cáo riêng cho lượt lịch sử này.'}
          </div>
        )}
        {(isTruncated || reportCollapsed) && turn.has_report && (
          <BusyButton
            title={isTruncated ? 'Xem đầy đủ báo cáo lượt này ▾' : 'Mở rộng báo cáo lượt này ▾'}
            variant="outline"
            isBusy={Boolean(store.loadingTurnIds[turn.turn_id])}
            fullWidth
            onClick={() => {
              setReportCollapsed(false);
              if (isTruncated) {
                store.fetchFullTurnReport(turn.task_id, turn.turn_id);
              }
            }}
          />
        )}
        {!isTruncated && !reportCollapsed && isLongReport && turn.has_report && (
          <button
            type="button"
            onClick={() => setReportCollapsed(true)}
            className="self-start px-3 py-1 rounded-full border border-[#E2E8F0] bg-[#F8FAFC] text-[#475569] text-[11.5px] font-bold"
          >
            Thu gọn báo cáo ▴
          </button>
        )}
      </BridgeCard>

      <BridgeCard>
        <button
          type="button"
          onClick={() => setShowTech((v) => !v)}
          className="flex items-center justify-between text-[13px] font-bold text-[#0F172A]"
        >
          <span>Chi tiết kỹ thuật (Tệp, Model, Prompt)</span>
          {showTech ? <ChevronUp className="w-4 h-4 text-[#64748B]" /> : <ChevronDown className="w-4 h-4 text-[#64748B]" />}
        </button>
        {showTech && (
          <div className="flex flex-col gap-2 pt-2 border-t border-[#F1F5F9]">
            {turn.routing_badge && (
              <div className="text-[12px] text-[#334155]">
                <b>Điều phối:</b> <span className="font-mono text-[#2563EB]">{turn.routing_badge}</span>
              </div>
            )}
            {liveStep.target_paths.length > 0 && (
              <div className="flex flex-col gap-1">
                <div className="text-[11.5px] font-bold text-[#475569]">Tệp mục tiêu ({liveStep.target_paths.length}):</div>
                {liveStep.target_paths.map((p) => (
                  <div key={p} className="text-[11px] font-mono text-[#0F172A] bg-[#F1F5F9] px-2 py-1 rounded-md break-all">
                    {p}
                  </div>
                ))}
              </div>
            )}
            {promptText && (
              <>
                <button
                  type="button"
                  disabled={loadingPrompt}
                  onClick={handleLoadFullPromptAndCopy}
                  className="self-start inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#EFF6FF] border border-[#BFDBFE] text-[11.5px] font-bold text-[#2563EB]"
                >
                  {loadingPrompt ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <Copy className="w-3.5 h-3.5" />}
                  {store.copiedKey === `cp_pr_${turn.turn_id}` ? 'Đã chép Prompt' : 'Chép Prompt kỹ thuật'}
                </button>
                <pre className="text-[11px] font-mono bg-[#F1F5F9] border border-[#E2E8F0] p-2.5 rounded-xl overflow-x-auto whitespace-pre-wrap break-words text-[#334155]">
                  {promptText}
                </pre>
              </>
            )}
          </div>
        )}
        {turn.can_retry && turn.operation_id && (
          <BusyButton
            title="Chạy lại bước này"
            icon={<RotateCcw className="w-4 h-4" />}
            variant="primary"
            isBusy={store.isActionBusy(`retry_${turn.operation_id}`)}
            fullWidth
            onClick={() => {
              void store.dispatchCommand(`retry_${turn.operation_id}`, 'retry_step', {
                operation_id: turn.operation_id,
              });
              onClose();
            }}
          />
        )}
      </BridgeCard>
    </BottomSheet>
  );
};

const FlowcardDetailSheet: React.FC<{
  step: MobileOriginalStepDto;
  onClose: () => void;
  onOpenPermissions: () => void;
  onOpenTurn: (t: MobileWorkflowTurnDto) => void;
}> = ({ step, onClose, onOpenPermissions, onOpenTurn }) => {
  const store = useBridgeStore();
  const coordName =
    (store.state.settings.coordinator_agent ?? 'codex').toLowerCase() === 'carbon'
      ? 'Carbon'
      : 'Codex';
  const liveStep = store.state.workflows.original_steps.find((s) => s.task_id === step.task_id) ?? step;
  const [question, setQuestion] = useState('');
  const [answer, setAnswer] = useState('');

  const storeAnswer = store.state.workflows.v31_flowcard_answer;
  const effectiveAnswer =
    answer || (storeAnswer && storeAnswer.step_id === liveStep.task_id ? storeAnswer.text : '');
  const pendingPerms = liveStep.pending_permission_items ?? [];

  return (
    <BottomSheet
      open
      title={`Bước ${liveStep.step_number}: ${liveStep.title}`}
      subtitle={liveStep.task_id}
      onClose={onClose}
    >
      {pendingPerms.length > 0 && (
        <BusyButton
          title={`Xem yêu cầu & Xử lý quyền (${pendingPerms.length})`}
          icon={<ListChecks className="w-4 h-4" />}
          variant="amber"
          fullWidth
          onClick={onOpenPermissions}
        />
      )}

      <BridgeCard>
        <div className="text-[12.5px] font-bold text-[#0F172A]">Mục tiêu</div>
        <div className="text-[13px] text-[#334155] leading-relaxed">
          {liveStep.objective || 'Theo kế hoạch đã duyệt.'}
        </div>
        <div className="text-[12.5px] font-bold text-[#0F172A] pt-1">
          Tệp mục tiêu ({liveStep.target_paths.length})
        </div>
        <div className="flex flex-col gap-1.5">
          {liveStep.target_paths.map((p) => (
            <div
              key={p}
              className="flex items-center gap-2 px-2.5 py-2 rounded-lg bg-[#F1F5F9] text-[11.5px] font-mono text-[#0F172A] break-all"
            >
              <FileCode2 className="w-3.5 h-3.5 text-[#2563EB] shrink-0" />
              <span className="min-w-0 flex-1">{p}</span>
            </div>
          ))}
        </div>
      </BridgeCard>

      <BridgeCard>
        <div className="text-[13px] font-bold text-[#0F172A]">Hỏi {coordName} tại Flowcard (Chỉ đọc)</div>
        <div className="flex gap-2">
          <input
            value={question}
            onChange={(e) => setQuestion(e.target.value)}
            placeholder="Ví dụ: Vì sao bước này bị dừng?"
            className="flex-1 min-w-0 rounded-xl border border-[#CBD5E1] bg-white px-3 py-2 text-[13px] focus:outline-none focus:border-[#2563EB]"
          />
          <BusyButton
            title="Hỏi"
            variant="primary"
            isBusy={store.isActionBusy(`ask_fc_${liveStep.task_id}`)}
            disabled={!question.trim()}
            onClick={() =>
              void store.dispatchCommand(
                `ask_fc_${liveStep.task_id}`,
                'v31_ask_codex_step',
                {
                  workflow_id: liveStep.task_id,
                  step_id: liveStep.task_id,
                  question: question.trim(),
                },
                {
                  successToast: '',
                  onResponse: (resp) => {
                    const txt = typeof resp.data?.answer === 'string' ? resp.data.answer : resp.message || '';
                    setAnswer(txt);
                  },
                },
              )
            }
          />
        </div>
        {effectiveAnswer && (
          <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[12.5px] text-[#0F172A]">
            <MarkdownView content={effectiveAnswer} onCopy={(t) => store.copyText(t)} />
          </div>
        )}
        <div className="grid grid-cols-2 gap-2">
          <BusyButton
            title="Kiểm tra lại"
            icon={<RefreshCw className="w-3.5 h-3.5" />}
            variant="outline"
            isBusy={store.isActionBusy(`rec_fc_${liveStep.task_id}`)}
            onClick={() =>
              void store.dispatchCommand(
                `rec_fc_${liveStep.task_id}`,
                'v31_recheck_step',
                { workflow_id: liveStep.task_id, step_id: liveStep.task_id },
                {
                  successToast: '',
                  onResponse: (resp) => {
                    const txt = typeof resp.data?.answer === 'string' ? resp.data.answer : resp.message || '';
                    setAnswer(txt);
                  },
                },
              )
            }
          />
          <BusyButton
            title="Phân tích nguyên nhân"
            variant="outline"
            isBusy={store.isActionBusy(`rca_fc_${liveStep.task_id}`)}
            onClick={() =>
              void store.dispatchCommand(
                `rca_fc_${liveStep.task_id}`,
                'v31_analyze_rca',
                { workflow_id: liveStep.task_id, step_id: liveStep.task_id },
                {
                  successToast: '',
                  onResponse: (resp) => {
                    const txt = typeof resp.data?.root_cause === 'string' ? resp.data.root_cause : resp.message || '';
                    setAnswer(txt);
                  },
                },
              )
            }
          />
        </div>
      </BridgeCard>

      {liveStep.turns.length > 0 && (
        <BridgeCard>
          <div className="text-[13px] font-bold text-[#0F172A]">Các lượt thực hiện ({liveStep.turns.length})</div>
          <div className="flex flex-col gap-1.5">
            {[...liveStep.turns].reverse().map((t) => (
              <TurnHistoryRowCard key={t.turn_id} turn={t} onClick={() => onOpenTurn(t)} />
            ))}
          </div>
        </BridgeCard>
      )}
    </BottomSheet>
  );
};

const AttachmentPreviewSheet: React.FC<{
  attachment: MobileStepAttachmentDto;
  onClose: () => void;
}> = ({ attachment, onClose }) => {
  const store = useBridgeStore();
  const [blobInfo, setBlobInfo] = useState<{ blob: Blob; url: string } | null>(null);
  const [textPreview, setTextPreview] = useState<string>('');
  const [loading, setLoading] = useState(true);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    setLoading(true);
    setFailed(false);
    void store.fetchAttachmentBlob(attachment).then(async (res) => {
      if (!active) return;
      if (!res) {
        setFailed(true);
        setLoading(false);
        return;
      }
      setBlobInfo(res);
      if (attachment.mime_type.startsWith('text/') || /\.(log|txt|csv|md|json)$/i.test(attachment.file_name)) {
        try {
          const txt = await res.blob.text();
          if (active) setTextPreview(txt.slice(0, 60000));
        } catch {
          // ignore
        }
      }
      setLoading(false);
    });
    return () => {
      active = false;
    };
  }, [attachment, store]);

  const handleShareOrDownload = async () => {
    if (!blobInfo) return;
    try {
      const file = new File([blobInfo.blob], attachment.file_name, { type: attachment.mime_type });
      if (navigator.canShare && navigator.canShare({ files: [file] })) {
        await navigator.share({ files: [file], title: attachment.file_name });
        return;
      }
    } catch {
      // fallback to download
    }
    const a = document.createElement('a');
    a.href = blobInfo.url;
    a.download = attachment.file_name;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
  };

  return (
    <BottomSheet
      open
      title={attachment.file_name}
      subtitle={`${attachment.size_label || ''} · ${attachment.mime_type}`}
      onClose={onClose}
    >
      {loading ? (
        <div className="py-10 flex items-center justify-center gap-2 text-[#475569] text-[13px]">
          <Loader2 className="w-5 h-5 animate-spin text-[#2563EB]" />
          Đang tải tệp từ Bridge PC...
        </div>
      ) : failed || !blobInfo ? (
        <div className="p-4 rounded-xl bg-[#FEF2F2] border border-[#FECACA] text-[#DC2626] text-[13px]">
          Không thể tải tệp '{attachment.file_name}' từ PC. Kiểm tra kết nối rồi thử lại.
        </div>
      ) : (
        <div className="flex flex-col gap-3">
          {attachment.media_kind === 'image' && (
            <img src={blobInfo.url} alt={attachment.file_name} className="w-full rounded-xl border border-[#E2E8F0]" />
          )}
          {attachment.media_kind === 'audio' && (
            <div className="p-3 rounded-xl bg-white border border-[#E2E8F0]">
              <audio controls src={blobInfo.url} className="w-full" />
            </div>
          )}
          {attachment.media_kind === 'video' && (
            <video controls playsInline src={blobInfo.url} className="w-full rounded-xl bg-black max-h-[360px]" />
          )}
          {textPreview && (
            <pre className="text-[11px] font-mono bg-white border border-[#E2E8F0] rounded-xl p-3 overflow-x-auto whitespace-pre-wrap break-words max-h-[360px]">
              {textPreview}
            </pre>
          )}
          <div className="grid grid-cols-2 gap-2">
            <BusyButton
              title="Tải xuống"
              icon={<Download className="w-4 h-4" />}
              variant="outline"
              onClick={() => {
                const a = document.createElement('a');
                a.href = blobInfo.url;
                a.download = attachment.file_name;
                document.body.appendChild(a);
                a.click();
                document.body.removeChild(a);
              }}
            />
            <BusyButton
              title="Chia sẻ / Lưu"
              icon={<Share2 className="w-4 h-4" />}
              variant="primary"
              onClick={() => void handleShareOrDownload()}
            />
          </div>
        </div>
      )}
    </BottomSheet>
  );
};
