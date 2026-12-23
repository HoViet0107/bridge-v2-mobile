import React from 'react';
import { ChevronDown, Folder } from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { connectionPalette } from '../core/theme';
import { BellIconButton } from './UiAtoms';

export const AppRootHeaderBar: React.FC = () => {
  const store = useBridgeStore();
  const conn = connectionPalette(store.connectionBadge);

  const activeProj =
    store.state.projects.find((p) => p.is_selected)?.name ||
    store.state.active_project_name ||
    'Chưa chọn dự án';

  const approvalSum = store.state.slots.reduce((acc, s) => acc + (s.pending_approval_count || 0), 0);
  const scopePending = store.state.workflows.original_steps.filter((s) => s.scope_expansion?.status === 'pending').length;
  const planSet = new Set<string>();
  for (const m of store.state.group_messages) {
    if (m.plan_card && !m.plan_card.linked_task_id) planSet.add(m.plan_card.plan_uid);
  }
  const effectiveBadge = Math.max(
    store.pendingActionCount > 0 ? store.pendingActionCount : store.unreadCount,
    approvalSum + scopePending + planSet.size,
  );
  const hasCritical = store.hasCriticalUnread || store.state.slots.some((s) => Boolean(s.error));

  return (
    <header className="sticky top-0 z-30 bg-white border-b border-[#E2E8F0] safe-pt">
      <div className="h-[52px] px-3 flex items-center gap-2">
        <button
          type="button"
          onClick={() => store.setShowProjectSheet(true)}
          className="inline-flex items-center gap-1.5 px-2.5 py-2 min-h-[38px] rounded-[10px] bg-[#F1F5F9] border border-[#E2E8F0] max-w-[48%] min-w-0 active:bg-[#E2E8F0]"
        >
          <Folder className="w-3.5 h-3.5 text-[#2563EB] shrink-0" />
          <span className="text-[12.5px] font-semibold text-[#0F172A] truncate">Dự án: {activeProj}</span>
          <ChevronDown className="w-3.5 h-3.5 text-[#475569] shrink-0" />
        </button>

        <div className="flex-1" />

        <button
          type="button"
          onClick={() => {
            if (!store.endpoint) store.setShowPairingSheet(true);
            else void store.forceFullRefresh();
          }}
          className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-[11px] font-semibold whitespace-nowrap shrink-0"
          style={{
            color: conn.fg,
            backgroundColor: conn.bg,
            border: `1px solid ${conn.border}`,
          }}
        >
          <span className="w-[7px] h-[7px] rounded-full shrink-0" style={{ backgroundColor: conn.dot }} />
          {conn.label}
        </button>

        <BellIconButton
          unreadCount={effectiveBadge}
          hasCritical={hasCritical}
          hasPending={store.pendingActionCount > 0 || effectiveBadge > 0}
          onClick={() => store.setShowNotifSheet(true)}
        />
      </div>
    </header>
  );
};
