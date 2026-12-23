import type { MobileSyncEventDto, MobileSyncStateDto } from './types';

export type BridgeNotificationLevel = 'N0' | 'N1' | 'N2' | 'N3' | 'N4';
export type BridgeNotificationCategory =
  | 'agentReply'
  | 'planProposal'
  | 'permissionScope'
  | 'acceptance'
  | 'workflowProgress'
  | 'budgetAndSystem'
  | 'connectionHealth';
export type BridgeNotificationResolution =
  | 'infoOnly'
  | 'pendingAction'
  | 'resolvedLocal'
  | 'resolvedOnPC'
  | 'expiredOrUnavailable';

export interface BridgeNotificationItem {
  id: string;
  semanticKey: string;
  seqId: number;
  level: BridgeNotificationLevel;
  category: BridgeNotificationCategory;
  title: string;
  body: string;
  tone: string;
  createdAtMs: number;
  isRead: boolean;
  resolution: BridgeNotificationResolution;
  resolvedNote: string;
  targetPage: number;
  targetSlot: number;
  targetTaskId: string;
  targetPlanUid: string;
}

export interface NotificationPreferences {
  inAppBannersEnabled: boolean;
  allowDirectReplies: boolean;
  allowPlanProposals: boolean;
  allowPermissionsAndScope: boolean;
  allowAcceptanceAndCompletion: boolean;
  allowWorkflowProgress: boolean;
  allowBudgetAndSystem: boolean;
  quietHoursEnabled: boolean;
  quietStartHour: number;
  quietEndHour: number;
  quietAllowCriticalN4: boolean;
}

export const DEFAULT_NOTIF_PREFS: NotificationPreferences = {
  inAppBannersEnabled: true,
  allowDirectReplies: true,
  allowPlanProposals: true,
  allowPermissionsAndScope: true,
  allowAcceptanceAndCompletion: true,
  allowWorkflowProgress: true,
  allowBudgetAndSystem: true,
  quietHoursEnabled: false,
  quietStartHour: 23,
  quietEndHour: 7,
  quietAllowCriticalN4: true,
};

export interface NotificationBannerPayload {
  id: string;
  variant: 'infoOrResult' | 'decisionRequired' | 'criticalAlert' | 'coalescedReconnect';
  level: BridgeNotificationLevel;
  title: string;
  body: string;
  tone: string;
  targetPage: number;
  targetSlot: number;
  targetTaskId: string;
  targetPlanUid: string;
  notificationItemId?: string;
}

const ITEMS_KEY = 'bridge_pwa_notifications_v1';
const PREFS_KEY = 'bridge_pwa_notif_prefs_v1';

export function priorityRank(level: BridgeNotificationLevel): number {
  switch (level) {
    case 'N4': return 4;
    case 'N3': return 3;
    case 'N2': return 2;
    case 'N1': return 1;
    default: return 0;
  }
}

export function classifyNotification(params: {
  title: string;
  body: string;
  tone: string;
  targetPage: number;
  targetTaskId: string;
  targetPlanUid: string;
  allowSoundAndLockscreen: boolean;
}): { level: BridgeNotificationLevel; category: BridgeNotificationCategory; isActionable: boolean } {
  if (!params.allowSoundAndLockscreen) {
    const cat: BridgeNotificationCategory = params.targetTaskId
      ? 'workflowProgress'
      : params.targetPage === 0
      ? 'agentReply'
      : 'workflowProgress';
    return { level: 'N1', category: cat, isActionable: false };
  }
  const low = `${params.title} ${params.body}`.toLowerCase();
  if (params.targetPlanUid || low.includes('kế hoạch')) {
    return { level: 'N3', category: 'planProposal', isActionable: true };
  }
  if (
    low.includes('phạm vi') ||
    low.includes('quyền ghi') ||
    low.includes('duyệt quyền') ||
    low.includes('phê duyệt') ||
    low.includes('tái đánh giá') ||
    low.includes('chờ bạn')
  ) {
    return { level: 'N3', category: 'permissionScope', isActionable: true };
  }
  if (low.includes('nghiệm thu')) {
    return { level: 'N3', category: 'acceptance', isActionable: true };
  }
  if (
    params.tone.toLowerCase() === 'red' ||
    low.includes('nghiêm trọng') ||
    low.includes('hết ngân sách') ||
    low.includes('mất kết nối')
  ) {
    return { level: 'N4', category: 'budgetAndSystem', isActionable: true };
  }
  return {
    level: 'N3',
    category: params.targetTaskId ? 'workflowProgress' : 'agentReply',
    isActionable: true,
  };
}

export function isQuietHoursNow(prefs: NotificationPreferences, date = new Date()): boolean {
  if (!prefs.quietHoursEnabled) return false;
  const h = date.getHours();
  if (prefs.quietStartHour === prefs.quietEndHour) return false;
  if (prefs.quietStartHour < prefs.quietEndHour) {
    return h >= prefs.quietStartHour && h < prefs.quietEndHour;
  }
  return h >= prefs.quietStartHour || h < prefs.quietEndHour;
}

export function semanticKeyFor(
  category: BridgeNotificationCategory,
  taskId: string,
  planUid: string,
  title: string,
  body: string,
): string {
  if (planUid) return `plan:${planUid}`;
  if (category === 'permissionScope' && taskId) return `scope:${taskId}`;
  if (category === 'acceptance' && taskId) return `accept:${taskId}`;
  if (taskId) return `task:${taskId}:${title.slice(0, 32)}`;
  return `msg:${title.slice(0, 32)}:${body.slice(0, 24)}`;
}

export function loadStoredNotifications(): BridgeNotificationItem[] {
  try {
    const raw = localStorage.getItem(ITEMS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export function saveStoredNotifications(items: BridgeNotificationItem[]): void {
  try {
    localStorage.setItem(ITEMS_KEY, JSON.stringify(items.slice(0, 200)));
  } catch {
    // ignore quota errors
  }
}

export function loadStoredNotifPrefs(): NotificationPreferences {
  try {
    const raw = localStorage.getItem(PREFS_KEY);
    if (!raw) return DEFAULT_NOTIF_PREFS;
    return { ...DEFAULT_NOTIF_PREFS, ...JSON.parse(raw) };
  } catch {
    return DEFAULT_NOTIF_PREFS;
  }
}

export function saveStoredNotifPrefs(prefs: NotificationPreferences): void {
  try {
    localStorage.setItem(PREFS_KEY, JSON.stringify(prefs));
  } catch {
    // ignore quota errors
  }
}

export function reconcileNotifications(
  items: BridgeNotificationItem[],
  state: MobileSyncStateDto,
): { items: BridgeNotificationItem[]; changed: boolean } {
  let changed = false;
  const allPlans = [
    ...state.group_messages.map((m) => m.plan_card).filter(Boolean),
    ...(state.slots.find((s) => s.slot_id === 'codex')?.messages.map((m) => m.plan_card).filter(Boolean) ?? []),
  ];

  const next = items.map((item) => {
    if (item.resolution !== 'pendingAction') return item;
    if (item.targetPlanUid) {
      const matched = allPlans.find((p) => p && p.plan_uid === item.targetPlanUid);
      if (matched && matched.linked_task_id) {
        changed = true;
        return {
          ...item,
          resolution: 'resolvedOnPC' as const,
          resolvedNote: `Đã phê duyệt thành ${matched.linked_task_id}`,
        };
      }
    }
    if (item.category === 'permissionScope' && item.targetTaskId) {
      if (state.workflows.active_task_id === item.targetTaskId) {
        const hasPendingScope = state.workflows.original_steps.some((s) => s.scope_expansion?.status === 'pending');
        const hasWriteBlocker =
          state.workflows.banner_kind === 'write_permission' ||
          state.workflows.control_state === 'awaiting_write_approval';
        if (!hasPendingScope && !hasWriteBlocker && state.workflows.attention_steps_count === 0) {
          changed = true;
          return {
            ...item,
            resolution: 'resolvedOnPC' as const,
            resolvedNote: 'Quyền hoặc phạm vi đã được cập nhật',
          };
        }
      }
    }
    if (item.category === 'acceptance' && item.targetTaskId) {
      if (state.workflows.active_task_id === item.targetTaskId && state.workflows.user_accepted) {
        changed = true;
        return {
          ...item,
          resolution: 'resolvedOnPC' as const,
          resolvedNote: 'Quy trình đã được nghiệm thu',
        };
      }
    }
    return item;
  });

  return { items: next, changed };
}

export function ingestSyncEvents(params: {
  currentItems: BridgeNotificationItem[];
  events: MobileSyncEventDto[];
  baselineSeq: number;
  lastIngestedSeq: number;
  latestState?: MobileSyncStateDto | null;
  prefs: NotificationPreferences;
  masterEnabled: boolean;
  activeTab: number;
  activeChannel: string;
  viewedWorkflowId: string;
}): {
  items: BridgeNotificationItem[];
  lastIngestedSeq: number;
  banners: NotificationBannerPayload[];
} {
  const cutoff = Math.max(params.baselineSeq, params.lastIngestedSeq);
  const relevant = params.events.filter(
    (ev) => ev.seq_id > cutoff && (ev.notification != null || ev.kind === 'notification'),
  );
  if (relevant.length === 0) {
    if (params.latestState) {
      const rec = reconcileNotifications(params.currentItems, params.latestState);
      return { items: rec.items, lastIngestedSeq: params.lastIngestedSeq, banners: [] };
    }
    return { items: params.currentItems, lastIngestedSeq: params.lastIngestedSeq, banners: [] };
  }

  let nextLastSeq = params.lastIngestedSeq;
  let items = [...params.currentItems];
  const forBanner: BridgeNotificationItem[] = [];

  for (const ev of relevant) {
    nextLastSeq = Math.max(nextLastSeq, ev.seq_id);
    const n = ev.notification;
    const title = (n?.title ?? ev.title ?? '').trim();
    const body = (n?.body ?? ev.body ?? '').trim();
    const tone = n?.tone ?? ev.tone ?? 'blue';
    const targetPage = n?.target_page ?? ev.target_page ?? -1;
    const targetSlot = n?.target_slot ?? ev.target_slot ?? -1;
    const targetTaskId = n?.target_task_id ?? ev.target_task_id ?? '';
    const targetPlanUid = n?.target_plan_uid ?? ev.target_plan_uid ?? '';
    const allowSound = n?.allow_sound_and_lockscreen ?? ev.allow_sound_and_lockscreen ?? true;

    if (!title && !body) continue;
    const { level, category, isActionable } = classifyNotification({
      title,
      body,
      tone,
      targetPage,
      targetTaskId,
      targetPlanUid,
      allowSoundAndLockscreen: allowSound,
    });
    if (level === 'N0') continue;

    const categoryEnabled =
      level === 'N4' ||
      (category === 'agentReply' && params.prefs.allowDirectReplies) ||
      (category === 'planProposal' && params.prefs.allowPlanProposals) ||
      (category === 'permissionScope' && params.prefs.allowPermissionsAndScope) ||
      (category === 'acceptance' && params.prefs.allowAcceptanceAndCompletion) ||
      (category === 'workflowProgress' && params.prefs.allowWorkflowProgress) ||
      ((category === 'budgetAndSystem' || category === 'connectionHealth') && params.prefs.allowBudgetAndSystem);
    if (!categoryEnabled) continue;

    const semKey = semanticKeyFor(category, targetTaskId, targetPlanUid, title, body);
    const item: BridgeNotificationItem = {
      id: `n_${ev.seq_id}_${Math.random().toString(36).slice(2, 8)}`,
      semanticKey: semKey,
      seqId: ev.seq_id,
      level,
      category,
      title: title || 'Cập nhật từ Bridge V2',
      body,
      tone,
      createdAtMs: Date.now(),
      isRead: false,
      resolution: isActionable ? 'pendingAction' : 'infoOnly',
      resolvedNote: '',
      targetPage,
      targetSlot,
      targetTaskId,
      targetPlanUid,
    };

    const existingIdx = items.findIndex((i) => i.semanticKey === semKey && i.resolution === 'pendingAction');
    if (existingIdx >= 0) {
      items[existingIdx] = {
        ...items[existingIdx],
        title: item.title,
        body: item.body,
        seqId: item.seqId,
        createdAtMs: item.createdAtMs,
        isRead: false,
      };
    } else {
      items.unshift(item);
      if (items.length > 200) items = items.slice(0, 200);
    }

    if (priorityRank(level) >= priorityRank('N2')) {
      const alreadyOnTarget =
        (params.activeTab === 1 &&
          item.targetPage === 1 &&
          (!params.viewedWorkflowId || !item.targetTaskId || params.viewedWorkflowId === item.targetTaskId)) ||
        (params.activeTab === 0 &&
          item.targetPage === 0 &&
          !item.targetPlanUid &&
          (params.activeChannel === 'group' || params.activeChannel === 'codex'));
      if (!alreadyOnTarget) {
        forBanner.push(item);
      }
    }
  }

  if (params.latestState) {
    items = reconcileNotifications(items, params.latestState).items;
  }

  const banners: NotificationBannerPayload[] = [];
  if (params.masterEnabled && params.prefs.inAppBannersEnabled && forBanner.length > 0) {
    const quiet = isQuietHoursNow(params.prefs);
    const allowed = forBanner.filter((i) => !quiet || (i.level === 'N4' && params.prefs.quietAllowCriticalN4));
    if (allowed.length > 3) {
      const highest = allowed.reduce((a, b) => (priorityRank(a.level) >= priorityRank(b.level) ? a : b));
      banners.push({
        id: `storm_${highest.seqId}`,
        variant: 'coalescedReconnect',
        level: highest.level,
        title: `Có ${allowed.length} thông báo mới khi kết nối lại`,
        body: 'Chạm để mở Trung tâm Thông báo.',
        tone: highest.tone,
        targetPage: -1,
        targetSlot: -1,
        targetTaskId: '',
        targetPlanUid: '',
      });
    } else {
      for (const item of allowed) {
        banners.push({
          id: item.id,
          variant:
            item.level === 'N4'
              ? 'criticalAlert'
              : item.level === 'N3'
              ? 'decisionRequired'
              : 'infoOrResult',
          level: item.level,
          title: item.title,
          body: item.body,
          tone: item.tone,
          targetPage: item.targetPage,
          targetSlot: item.targetSlot,
          targetTaskId: item.targetTaskId,
          targetPlanUid: item.targetPlanUid,
          notificationItemId: item.id,
        });
      }
    }
  }

  return { items, lastIngestedSeq: nextLastSeq, banners };
}
