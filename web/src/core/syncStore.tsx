import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { decryptDiscoveryRecord, deriveWebPasswordKeys, parsePairingInput } from './btun1';
import {
  DEFAULT_NOTIF_PREFS,
  ingestSyncEvents,
  loadStoredNotifications,
  loadStoredNotifPrefs,
  reconcileNotifications,
  saveStoredNotifications,
  saveStoredNotifPrefs,
  type BridgeNotificationItem,
  type NotificationBannerPayload,
  type NotificationPreferences,
} from './notificationStore';
import {
  displayEndpoint,
  EMPTY_STATE,
  httpBaseUrl,
  isCloudflareEndpoint,
  normalizeState,
  wsBaseUrl,
  type CommandResponseDto,
  type ConnectionBadgeState,
  type MobileStepAttachmentDto,
  type MobileSyncStateDto,
  type PairedEndpointConfig,
  type SyncEnvelopeDto,
} from './types';

const ENDPOINT_KEY = 'bridge_pwa_endpoint_v1';
const SNAPSHOT_KEY = 'bridge_pwa_snapshot_v1';

const RETRYABLE_ACTIONS = new Set([
  'streamlined_luna_commit',
  'streamlined_apply_gitignore',
  'streamlined_dismiss_commit',
  'streamlined_start_step',
  'run_primary_step',
  'step_next_orchestration',
  'pause_orchestration',
  'resume_orchestration',
  'select_task',
  'select_project',
  'set_execution_mode',
  'sync_bridge_docs',
  'ensure_bridge_gitignore',
]);

const READONLY_ACTIONS = new Set([
  'read_artifact_detail',
  'list_workspace_files',
  'v31_ask_codex_step',
  'v31_recheck_step',
  'v31_analyze_rca',
  'v31_set_device_view',
  'test_mobile_push',
  'read_full_message',
  'read_full_turn_report',
]);

const SLOT_INDEX_IDS = [
  'codex',
  'hydrogen',
  'neon',
  'carbon',
  'flexible',
  'agent6',
  'neon_orchestrator',
  'carbon_orchestrator',
];

function genUuid(): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return crypto.randomUUID();
  }
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
    const r = (Math.random() * 16) | 0;
    return (c === 'x' ? r : (r & 0x3) | 0x8).toString(16);
  });
}

function loadStoredEndpoint(): PairedEndpointConfig | null {
  try {
    const raw = localStorage.getItem(ENDPOINT_KEY);
    if (!raw) return null;
    const ep = JSON.parse(raw) as PairedEndpointConfig;
    if (!ep || !ep.host || !ep.token) return null;
    return ep;
  } catch {
    return null;
  }
}

function saveStoredEndpoint(ep: PairedEndpointConfig | null): void {
  try {
    if (!ep) localStorage.removeItem(ENDPOINT_KEY);
    else localStorage.setItem(ENDPOINT_KEY, JSON.stringify(ep));
  } catch {
    // ignore storage failures
  }
}

function loadStoredSnapshot(): MobileSyncStateDto | null {
  try {
    const raw = localStorage.getItem(SNAPSHOT_KEY);
    if (!raw) return null;
    return normalizeState(JSON.parse(raw));
  } catch {
    return null;
  }
}

function saveStoredSnapshot(st: MobileSyncStateDto | null): void {
  try {
    if (!st) localStorage.removeItem(SNAPSHOT_KEY);
    else localStorage.setItem(SNAPSHOT_KEY, JSON.stringify(st));
  } catch {
    // ignore quota errors
  }
}

function isGatewayErrorStatus(status: number, contentType: string): boolean {
  if ([530, 502, 503, 521, 522].includes(status)) return true;
  if (contentType.toLowerCase().includes('text/html') && status >= 400) return true;
  return false;
}

function inferDomain(action: string, payload: Record<string, unknown>): string {
  if (typeof payload.domain === 'string' && payload.domain) return payload.domain;
  if (action === 'send_message') return 'chat';
  if (
    [
      'vcp_local_commit',
      'v31_prepare_commit_candidate',
      'v31_select_candidate_hunks',
      'v31_create_commit_candidate',
      'v31_approve_commit_candidate',
      'v31_execute_luna_commit',
      'v31_reconcile_commit',
    ].includes(action)
  ) {
    return 'commit';
  }
  if (
    [
      'decide_scope_expansion',
      'approve_task_write',
      'request_write_approval',
      'request_scope_expansion',
      'reconcile_ownership',
      'v31_grant_decision',
      'v31_decide_permission_request',
      'v31_revoke_grant',
      'v31_reconcile_lock',
      'decide_approval',
    ].includes(action)
  ) {
    return 'grants';
  }
  if (action === 'v31_run_quality_check') return 'quality';
  if (action === 'sync_bridge_docs' || action === 'ensure_bridge_gitignore') return 'artifacts';
  return 'workflow';
}

export interface ToastPayload {
  message: string;
  tone: string;
  targetPage?: number;
  targetSlot?: number;
  targetTaskId?: string;
  targetPlanUid?: string;
}

export interface PairParams {
  host: string;
  port: number;
  pin: string;
  nonce?: string;
  scheme?: string;
  mode?: string;
  tunnelKey?: string;
}

export interface BridgeStoreContextValue {
  endpoint: PairedEndpointConfig | null;
  state: MobileSyncStateDto;
  connectionBadge: ConnectionBadgeState;
  isConnectedToPc: boolean;
  lastSeqId: number;
  selectedTab: number;
  setSelectedTab: (tab: number) => void;
  selectedChannel: string;
  setSelectedChannel: (ch: string) => void;
  interactionOpenChannel: string | null;
  setInteractionOpenChannel: (ch: string | null) => void;
  viewedWorkflowId: string | null;
  setViewedWorkflowId: (id: string | null) => void;
  selectedAgentSlotId: string | null;
  setSelectedAgentSlotId: (id: string | null) => void;
  selectedArtifactId: string | null;
  setSelectedArtifactId: (id: string | null) => void;
  selectedSettingsPage: string | null;
  setSelectedSettingsPage: (pageId: string | null) => void;
  openSettingsPage: (pageId: string) => void;
  copiedKey: string;
  chatMode: 'exchange' | 'survey' | 'quality_check' | 'plan' | 'adjust_plan';
  setChatMode: (m: 'exchange' | 'survey' | 'quality_check' | 'plan' | 'adjust_plan') => void;
  surveyTarget: 'auto' | 'hydrogen' | 'helium';
  setSurveyTarget: (t: 'auto' | 'hydrogen' | 'helium') => void;
  showPairingSheet: boolean;
  setShowPairingSheet: (v: boolean) => void;
  showProjectSheet: boolean;
  setShowProjectSheet: (v: boolean) => void;
  showNotifSheet: boolean;
  setShowNotifSheet: (v: boolean) => void;
  pendingFocusPlanUid: string;
  clearPendingFocusPlan: () => void;
  pendingFocusTaskId: string;
  clearPendingFocusTask: () => void;
  getDraft: (channel: string) => string;
  setDraft: (channel: string, value: string) => void;
  isActionBusy: (key: string) => boolean;
  toast: ToastPayload | null;
  dismissToast: () => void;
  showToast: (t: ToastPayload | string, tone?: string) => void;
  copyText: (text: string, label?: string, copyKey?: string) => void;
  // Notifications
  notifications: BridgeNotificationItem[];
  unreadCount: number;
  pendingActionCount: number;
  hasCriticalUnread: boolean;
  notifPrefs: NotificationPreferences;
  updateNotifPrefs: (patch: Partial<NotificationPreferences>) => void;
  resetNotifPrefs: () => void;
  activeBanner: NotificationBannerPayload | null;
  dismissBanner: () => void;
  openBanner: (b: NotificationBannerPayload) => void;
  markNotifRead: (id: string) => void;
  markAllNotifRead: () => void;
  markNotifResolvedLocal: (id: string) => void;
  // Expanded untruncated caches
  expandedMessages: Record<string, { body: string; translatedVi: string }>;
  loadingMessageUids: Record<string, boolean>;
  fetchFullMessage: (slotId: string, messageUid: string, messageId: number) => void;
  expandedTurnReports: Record<string, { report: string; translatedVi: string; prompt: string }>;
  loadingTurnIds: Record<string, boolean>;
  fetchFullTurnReport: (taskId: string, turnId: string) => void;
  // Actions
  pairWithPC: (params: PairParams) => Promise<boolean>;
  loginWithPassword: (params: {
    pcId: string;
    password: string;
    directHost?: string;
    ntfyServer?: string;
  }) => Promise<boolean>;
  revokeAndUnpair: () => Promise<void>;
  unpairLocal: () => void;
  forceFullRefresh: () => Promise<void>;
  refreshDiscovery: (force?: boolean) => Promise<boolean>;
  dispatchCommand: (
    busyKey: string,
    action: string,
    payload?: Record<string, unknown>,
    opts?: {
      successToast?: string;
      suppressErrorToast?: boolean | ((errMsg: string) => boolean);
      onError?: (err: string) => void;
      onResponse?: (resp: CommandResponseDto) => void;
    },
  ) => Promise<void>;
  navigateToWorkflowStep: (taskId: string) => void;
  navigateToPlanCard: (planUid: string) => void;
  navigateToOrchestratorHistory: (slotId: string) => void;
  stepAttachmentAuthUrl: (att: MobileStepAttachmentDto) => string | null;
  fetchAttachmentBlob: (att: MobileStepAttachmentDto) => Promise<{ blob: Blob; url: string } | null>;
  uploadChatImage: (blob: Blob, fileName: string, mimeType: string) => Promise<import('./types').MobileChatImageDto>;
  fetchChatImageBlob: (img: import('./types').MobileChatImageDto) => Promise<{ blob: Blob; url: string } | null>;
}

const BridgeStoreContext = createContext<BridgeStoreContextValue | null>(null);

export const BridgeStoreProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const initialEp = useMemo(() => loadStoredEndpoint(), []);
  const initialSnap = useMemo(() => loadStoredSnapshot(), []);

  const [endpoint, setEndpoint] = useState<PairedEndpointConfig | null>(initialEp);
  const [state, setState] = useState<MobileSyncStateDto>(initialSnap ?? EMPTY_STATE);
  const [lastSeqId, setLastSeqId] = useState<number>(initialSnap?.seq_id ?? 0);
  const [serverBootId, setServerBootId] = useState<string>(initialEp?.serverBootId ?? initialSnap?.server_boot_id ?? '');
  const [connectionBadge, setConnectionBadge] = useState<ConnectionBadgeState>(
    initialEp ? { kind: 'connecting' } : { kind: 'unpaired' },
  );

  // Navigation & UI
  const [selectedTab, setSelectedTab] = useState<number>(0);
  const [selectedChannel, setSelectedChannel] = useState<string>('group');
  const [interactionOpenChannel, setInteractionOpenChannel] = useState<string | null>(null);
  const [viewedWorkflowId, setViewedWorkflowId] = useState<string | null>(null);
  const [selectedAgentSlotId, setSelectedAgentSlotId] = useState<string | null>(null);
  const [selectedArtifactId, setSelectedArtifactId] = useState<string | null>(null);
  const [selectedSettingsPage, setSelectedSettingsPage] = useState<string | null>(null);
  const [copiedKey, setCopiedKey] = useState<string>('');
  const [chatMode, setChatMode] = useState<'exchange' | 'survey' | 'quality_check' | 'plan' | 'adjust_plan'>('exchange');
  const [surveyTarget, setSurveyTarget] = useState<'auto' | 'hydrogen' | 'helium'>('auto');
  const [showPairingSheet, setShowPairingSheet] = useState<boolean>(false);
  const [showProjectSheet, setShowProjectSheet] = useState<boolean>(false);
  const [showNotifSheet, setShowNotifSheet] = useState<boolean>(false);
  const [pendingFocusPlanUid, setPendingFocusPlanUid] = useState<string>('');
  const [pendingFocusTaskId, setPendingFocusTaskId] = useState<string>('');
  const [drafts, setDrafts] = useState<Record<string, string>>({});
  const [busyKeys, setBusyKeys] = useState<Set<string>>(() => new Set());
  const [toast, setToast] = useState<ToastPayload | null>(null);

  // Notifications
  const [notifications, setNotifications] = useState<BridgeNotificationItem[]>(() => loadStoredNotifications());
  const [notifPrefs, setNotifPrefs] = useState<NotificationPreferences>(() => loadStoredNotifPrefs());
  const [activeBanner, setActiveBanner] = useState<NotificationBannerPayload | null>(null);
  const bannerQueueRef = useRef<NotificationBannerPayload[]>([]);
  const bannerTimerRef = useRef<number | null>(null);
  const lastIngestedSeqRef = useRef<number>(0);

  // Expanded full text caches
  const [expandedMessages, setExpandedMessages] = useState<Record<string, { body: string; translatedVi: string }>>({});
  const [loadingMessageUids, setLoadingMessageUids] = useState<Record<string, boolean>>({});
  const [expandedTurnReports, setExpandedTurnReports] = useState<
    Record<string, { report: string; translatedVi: string; prompt: string }>
  >({});
  const [loadingTurnIds, setLoadingTurnIds] = useState<Record<string, boolean>>({});

  // Mutable refs for async loops
  const endpointRef = useRef<PairedEndpointConfig | null>(endpoint);
  endpointRef.current = endpoint;
  const stateRef = useRef<MobileSyncStateDto>(state);
  stateRef.current = state;
  const lastSeqRef = useRef<number>(lastSeqId);
  lastSeqRef.current = lastSeqId;
  const bootIdRef = useRef<string>(serverBootId);
  bootIdRef.current = serverBootId;
  const tabRef = useRef<number>(selectedTab);
  tabRef.current = selectedTab;
  const channelRef = useRef<string>(selectedChannel);
  channelRef.current = selectedChannel;
  const viewedWfRef = useRef<string | null>(viewedWorkflowId);
  viewedWfRef.current = viewedWorkflowId;
  const notifRef = useRef<BridgeNotificationItem[]>(notifications);
  notifRef.current = notifications;
  const notifPrefsRef = useRef<NotificationPreferences>(notifPrefs);
  notifPrefsRef.current = notifPrefs;

  const wsRef = useRef<WebSocket | null>(null);
  const wsPingTimerRef = useRef<number | null>(null);
  const wsReconnectTimerRef = useRef<number | null>(null);
  const reconnectAttemptRef = useRef<number>(0);
  const lastDiscoveryPollRef = useRef<number>(0);
  const catchUpInFlightRef = useRef<boolean>(false);
  const lastSyncActivityAtRef = useRef<number>(0);
  const lastCommandAtRef = useRef<number>(0);
  const toastTimerRef = useRef<number | null>(null);
  const copyKeyTimerRef = useRef<number | null>(null);
  const retryActionIdsRef = useRef<Record<string, string>>({});
  const blobCacheRef = useRef<Map<string, { blob: Blob; url: string }>>(new Map());
  const mountedRef = useRef<boolean>(true);
  const badgeRef = useRef<ConnectionBadgeState>(connectionBadge);
  badgeRef.current = connectionBadge;

  const isConnectedToPc = connectionBadge.kind === 'connected';

  const dismissToast = useCallback(() => {
    if (toastTimerRef.current) {
      window.clearTimeout(toastTimerRef.current);
      toastTimerRef.current = null;
    }
    setToast(null);
  }, []);

  const showToast = useCallback((t: ToastPayload | string, tone = 'blue') => {
    if (toastTimerRef.current) window.clearTimeout(toastTimerRef.current);
    const payload: ToastPayload = typeof t === 'string' ? { message: t, tone } : t;
    if (!payload.message) return;
    setToast(payload);
    const secs = Math.max(2, Math.min(12, stateRef.current.settings.toast_duration_secs || 6));
    toastTimerRef.current = window.setTimeout(() => {
      if (mountedRef.current) setToast(null);
    }, secs * 1000);
  }, []);

  const copyText = useCallback(
    (text: string, label = 'Đã sao chép vào bộ nhớ tạm.', copyKey?: string) => {
      const markCopied = () => {
        if (copyKey) {
          if (copyKeyTimerRef.current) window.clearTimeout(copyKeyTimerRef.current);
          setCopiedKey(copyKey);
          copyKeyTimerRef.current = window.setTimeout(() => {
            if (mountedRef.current) setCopiedKey('');
          }, 1800);
        }
        showToast(label, 'green');
      };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard
          .writeText(text)
          .then(markCopied)
          .catch(() => {
            try {
              const ta = document.createElement('textarea');
              ta.value = text;
              ta.style.position = 'fixed';
              ta.style.opacity = '0';
              document.body.appendChild(ta);
              ta.select();
              document.execCommand('copy');
              document.body.removeChild(ta);
              markCopied();
            } catch {
              showToast('Không thể sao chép tự động.', 'amber');
            }
          });
      } else {
        try {
          const ta = document.createElement('textarea');
          ta.value = text;
          ta.style.position = 'fixed';
          ta.style.opacity = '0';
          document.body.appendChild(ta);
          ta.select();
          document.execCommand('copy');
          document.body.removeChild(ta);
          markCopied();
        } catch {
          showToast('Không thể sao chép tự động.', 'amber');
        }
      }
    },
    [showToast],
  );

  const openSettingsPage = useCallback((pageId: string) => {
    setShowNotifSheet(false);
    setSelectedTab(4);
    setSelectedSettingsPage(pageId);
  }, []);

  const enqueueBanners = useCallback((incoming: NotificationBannerPayload[]) => {
    if (incoming.length === 0) return;
    // V4.0 §14: Auto-dismiss ALL in-app banner variants (including decisionRequired/criticalAlert)
    // after 6000ms while preserving pending actions in the durable notification inbox & Flowcard!
    const ttlMs = 6000;
    const present = (b: NotificationBannerPayload) => {
      if (bannerTimerRef.current) window.clearTimeout(bannerTimerRef.current);
      setActiveBanner(b);
      bannerTimerRef.current = window.setTimeout(() => {
        setActiveBanner(null);
        const next = bannerQueueRef.current.shift();
        if (next) present(next);
      }, ttlMs);
    };
    setActiveBanner((cur) => {
      if (!cur) {
        const [first, ...rest] = incoming;
        bannerQueueRef.current.push(...rest);
        window.setTimeout(() => present(first), 10);
        return first;
      }
      bannerQueueRef.current.push(...incoming);
      return cur;
    });
  }, []);

  const dismissBanner = useCallback(() => {
    if (bannerTimerRef.current) {
      window.clearTimeout(bannerTimerRef.current);
      bannerTimerRef.current = null;
    }
    const next = bannerQueueRef.current.shift() ?? null;
    setActiveBanner(next);
    if (next) {
      bannerTimerRef.current = window.setTimeout(() => {
        dismissBanner();
      }, 6000);
    }
  }, []);

  const applyAuthHeaders = useCallback((ep: PairedEndpointConfig, includeBearer = true): Record<string, string> => {
    const hdrs: Record<string, string> = {};
    if (includeBearer && ep.token) hdrs.Authorization = `Bearer ${ep.token}`;
    if (ep.tunnelKey && ep.tunnelKey.trim()) hdrs['X-Bridge-Tunnel-Key'] = ep.tunnelKey.trim();
    return hdrs;
  }, []);

  const stopWebSocket = useCallback(() => {
    if (wsReconnectTimerRef.current) {
      window.clearTimeout(wsReconnectTimerRef.current);
      wsReconnectTimerRef.current = null;
    }
    if (wsPingTimerRef.current) {
      window.clearInterval(wsPingTimerRef.current);
      wsPingTimerRef.current = null;
    }
    if (wsRef.current) {
      try {
        wsRef.current.onclose = null;
        wsRef.current.onerror = null;
        wsRef.current.onmessage = null;
        wsRef.current.close();
      } catch {
        // ignore
      }
      wsRef.current = null;
    }
  }, []);

  const unpairLocal = useCallback(() => {
    stopWebSocket();
    saveStoredEndpoint(null);
    saveStoredSnapshot(null);
    endpointRef.current = null;
    setEndpoint(null);
    setConnectionBadge({ kind: 'unpaired' });
    setLastSeqId(0);
    lastSeqRef.current = 0;
    setServerBootId('');
    bootIdRef.current = '';
    setState(EMPTY_STATE);
    stateRef.current = EMPTY_STATE;
    reconnectAttemptRef.current = 0;
    showToast('Đã ngắt ghép đôi thiết bị Web PWA này.', 'amber');
  }, [stopWebSocket, showToast]);

  const applyIncomingState = useCallback(
    (incomingRaw: Partial<MobileSyncStateDto>, seqId: number, incomingBoot?: string, forceAccept = false): boolean => {
      const incoming = normalizeState(incomingRaw);
      const resolvedBoot = (incomingBoot && incomingBoot.length > 0 ? incomingBoot : incoming.server_boot_id) || '';
      const bootChanged = Boolean(resolvedBoot && bootIdRef.current && resolvedBoot !== bootIdRef.current);

      if (bootChanged) {
        bootIdRef.current = resolvedBoot;
        setServerBootId(resolvedBoot);
        lastSeqRef.current = 0;
        setLastSeqId(0);
        if (endpointRef.current && endpointRef.current.serverBootId !== resolvedBoot) {
          const updated = { ...endpointRef.current, serverBootId: resolvedBoot };
          endpointRef.current = updated;
          setEndpoint(updated);
          saveStoredEndpoint(updated);
        }
      } else if (resolvedBoot && !bootIdRef.current) {
        bootIdRef.current = resolvedBoot;
        setServerBootId(resolvedBoot);
      }

      const targetSeq = Math.max(seqId, incoming.seq_id || 0);
      if (!bootChanged && !forceAccept) {
        if (targetSeq < lastSeqRef.current) return false;
        // Authoritative PC `seq_id` is strictly monotonic within a `server_boot_id`.
        // Only apply `domain_revisions` as a tie-breaker when `targetSeq === lastSeqRef.current`,
        // so stale cached/local revisions can never permanently drop newer async PC replies.
        if (targetSeq === lastSeqRef.current) {
          const curRevs = stateRef.current.domain_revisions || {};
          for (const [dom, curRev] of Object.entries(curRevs)) {
            const incRev = incoming.domain_revisions?.[dom];
            if (typeof incRev === 'number' && incRev < curRev) {
              return false;
            }
          }
        }
      }

      lastSyncActivityAtRef.current = Date.now();
      stateRef.current = incoming;
      lastSeqRef.current = Math.max(lastSeqRef.current, targetSeq);
      setState(incoming);
      setLastSeqId(lastSeqRef.current);
      saveStoredSnapshot(incoming);

      // Reconcile pending notifications
      const rec = reconcileNotifications(notifRef.current, incoming);
      if (rec.changed) {
        notifRef.current = rec.items;
        setNotifications(rec.items);
        saveStoredNotifications(rec.items);
      }

      // Mirror ntfy metadata if PC changed it
      const ep = endpointRef.current;
      if (ep && incoming.settings.mobile_ntfy_topic && ep.ntfyTopic !== incoming.settings.mobile_ntfy_topic) {
        const updated = {
          ...ep,
          ntfyTopic: incoming.settings.mobile_ntfy_topic,
          ntfyServer: incoming.settings.mobile_ntfy_server || ep.ntfyServer,
        };
        endpointRef.current = updated;
        setEndpoint(updated);
        saveStoredEndpoint(updated);
      }

      return true;
    },
    [],
  );

  const refreshDiscovery = useCallback(async (force = false): Promise<boolean> => {
    const ep = endpointRef.current;
    if (!ep || !isCloudflareEndpoint(ep)) return false;
    const discServer = (ep.discoveryServer || ep.ntfyServer || 'https://ntfy.sh').replace(/\/+$/, '').trim();
    const discTopic = (ep.discoveryTopic || '').trim();
    const tk = (ep.tunnelKey || '').trim();
    if (!discServer || !discTopic || tk.length < 16) return false;

    const now = Date.now();
    if (!force && now - lastDiscoveryPollRef.current < 12000) return false;
    lastDiscoveryPollRef.current = now;

    try {
      const controller = new AbortController();
      const t = window.setTimeout(() => controller.abort(), 7000);
      const res = await fetch(`${discServer}/${encodeURIComponent(discTopic)}/json?poll=1&since=24h`, {
        signal: controller.signal,
        cache: 'no-store',
      });
      window.clearTimeout(t);
      if (!res.ok) return false;
      const text = await res.text();
      let newest: ReturnType<typeof decryptDiscoveryRecord> = null;
      for (const line of text.split(/\r?\n/)) {
        if (!line.trim()) continue;
        try {
          const obj = JSON.parse(line) as { message?: string };
          if (typeof obj.message === 'string' && obj.message.startsWith('BTUN1.')) {
            const rec = decryptDiscoveryRecord(tk, obj.message);
            if (rec && (!newest || rec.ts >= newest.ts)) {
              newest = rec;
            }
          }
        } catch {
          // ignore malformed lines
        }
      }
      if (!newest) return false;
      const changed =
        newest.host.toLowerCase() !== ep.host.toLowerCase() ||
        ep.scheme.toLowerCase() !== 'https' ||
        ep.port !== 443;
      if (changed) {
        const updated: PairedEndpointConfig = {
          ...ep,
          host: newest.host,
          scheme: newest.scheme || 'https',
          port: newest.port > 0 ? newest.port : 443,
          mode: 'cloudflare',
        };
        endpointRef.current = updated;
        setEndpoint(updated);
        saveStoredEndpoint(updated);
        return true;
      }
      return false;
    } catch {
      return false;
    }
  }, []);

  const handleEnvelope = useCallback(
    (env: SyncEnvelopeDto) => {
      const incomingBoot = env.server_boot_id || env.state?.server_boot_id || '';
      const bootChanged = Boolean(incomingBoot && bootIdRef.current && incomingBoot !== bootIdRef.current);
      const force = Boolean(env.full_resync) || bootChanged;
      if (!force && env.seq_id <= lastSeqRef.current && env.seq_id !== 0) return;

      const baseline = force ? 0 : lastSeqRef.current;
      if (env.events && env.events.length > 0) {
        const normState = env.state ? normalizeState(env.state) : stateRef.current;
        const result = ingestSyncEvents({
          currentItems: notifRef.current,
          events: env.events,
          baselineSeq: baseline,
          lastIngestedSeq: lastIngestedSeqRef.current,
          latestState: env.state ? normState : null,
          prefs: notifPrefsRef.current,
          masterEnabled: normState.settings.notifications_enabled,
          activeTab: tabRef.current,
          activeChannel: channelRef.current,
          viewedWorkflowId: viewedWfRef.current ?? '',
        });
        lastIngestedSeqRef.current = result.lastIngestedSeq;
        notifRef.current = result.items;
        setNotifications(result.items);
        saveStoredNotifications(result.items);
        if (result.banners.length > 0 && document.visibilityState === 'visible') {
          enqueueBanners(result.banners);
        }
      }

      if (env.state) {
        const accepted = applyIncomingState(env.state, env.seq_id, incomingBoot, force);
        if (accepted && badgeRef.current.kind !== 'connected') {
          setConnectionBadge({ kind: 'connected', latencyMs: 12 });
        } else if (!accepted && !force && endpointRef.current) {
          void fetchDeltaCatchUp(true);
        }
      } else if (env.up_to_date) {
        lastSyncActivityAtRef.current = Date.now();
        if (incomingBoot && bootIdRef.current !== incomingBoot) {
          bootIdRef.current = incomingBoot;
          setServerBootId(incomingBoot);
        }
        if (env.seq_id >= lastSeqRef.current) {
          lastSeqRef.current = env.seq_id;
          setLastSeqId(env.seq_id);
        }
        if (badgeRef.current.kind !== 'connected') {
          setConnectionBadge({ kind: 'connected', latencyMs: 12 });
        }
      }
    },
    [applyIncomingState, enqueueBanners],
  );

  const fetchDeltaCatchUp = useCallback(
    async (forceFull = false, isDiscoveryRetry = false): Promise<boolean> => {
      const ep = endpointRef.current;
      if (!ep) return false;
      if (!forceFull && !isDiscoveryRetry && catchUpInFlightRef.current) return false;
      if (!forceFull && !isDiscoveryRetry) catchUpInFlightRef.current = true;
      try {
        const qSeq = forceFull ? 0 : lastSeqRef.current;
        const qBoot = encodeURIComponent(bootIdRef.current || '');
        const forceFlag = forceFull ? '&force=1' : '';
        const t0 = performance.now();
        const controller = new AbortController();
        const tm = window.setTimeout(() => controller.abort(), 18000);
        const res = await fetch(`${httpBaseUrl(ep)}/api/v1/sync?since_seq=${qSeq}&boot_id=${qBoot}${forceFlag}`, {
          headers: applyAuthHeaders(ep),
          signal: controller.signal,
          cache: 'no-store',
        });
        window.clearTimeout(tm);
        const latency = Math.max(1, Math.round(performance.now() - t0));
        const ct = res.headers.get('content-type') ?? '';

        if (res.status === 401) {
          unpairLocal();
          showToast('Phiên ghép đôi đã bị thu hồi từ máy tính PC. Vui lòng ghép nối lại.', 'red');
          return false;
        }
        if (!isDiscoveryRetry && isCloudflareEndpoint(ep) && (isGatewayErrorStatus(res.status, ct) || res.status === 404)) {
          const foundNew = await refreshDiscovery(true);
          if (foundNew) return fetchDeltaCatchUp(forceFull, true);
        }
        if (!res.ok) {
          setConnectionBadge({ kind: 'reconnecting', reason: `HTTP ${res.status}` });
          return false;
        }
        const env = (await res.json()) as SyncEnvelopeDto;
        const incomingBoot = env.server_boot_id || env.state?.server_boot_id || '';
        const bootChanged = Boolean(incomingBoot && bootIdRef.current && incomingBoot !== bootIdRef.current);
        const shouldForce = forceFull || Boolean(env.full_resync) || bootChanged || (env.seq_id < lastSeqRef.current && Boolean(env.state));

        if (env.state) {
          const accepted = applyIncomingState(env.state, env.seq_id, incomingBoot, shouldForce);
          if (!accepted && !shouldForce && endpointRef.current) {
            return fetchDeltaCatchUp(true, isDiscoveryRetry);
          }
        } else if (env.up_to_date) {
          lastSyncActivityAtRef.current = Date.now();
          if (env.seq_id >= lastSeqRef.current) {
            lastSeqRef.current = env.seq_id;
            setLastSeqId(env.seq_id);
          }
        }
        reconnectAttemptRef.current = 0;
        setConnectionBadge({ kind: 'connected', latencyMs: latency });
        return true;
      } catch {
        if (!isDiscoveryRetry && isCloudflareEndpoint(ep)) {
          const foundNew = await refreshDiscovery(false);
          if (foundNew) return fetchDeltaCatchUp(forceFull, true);
        }
        if (endpointRef.current) {
          setConnectionBadge({
            kind: 'reconnecting',
            reason: isCloudflareEndpoint(ep) ? 'Đang nối lại Cloudflare Tunnel...' : 'Đang nối lại Tailscale...',
          });
        }
        return false;
      } finally {
        if (!forceFull && !isDiscoveryRetry) catchUpInFlightRef.current = false;
      }
    },
    [applyAuthHeaders, applyIncomingState, refreshDiscovery, showToast, unpairLocal],
  );

  const startWebSocket = useCallback(() => {
    stopWebSocket();
    const ep = endpointRef.current;
    if (!ep) return;
    const encTok = encodeURIComponent(ep.token);
    const encBoot = encodeURIComponent(bootIdRef.current || '');
    const tkPart = ep.tunnelKey ? `&tk=${encodeURIComponent(ep.tunnelKey.trim())}` : '';
    const url = `${wsBaseUrl(ep)}/api/v1/ws?token=${encTok}${tkPart}&since_seq=${lastSeqRef.current}&boot_id=${encBoot}`;

    let ws: WebSocket;
    try {
      ws = new WebSocket(url);
    } catch {
      return;
    }
    wsRef.current = ws;
    let lastPingSentAt = 0;

    ws.onopen = () => {
      reconnectAttemptRef.current = 0;
      lastPingSentAt = performance.now();
      try {
        ws.send(JSON.stringify({ type: 'ping' }));
      } catch {
        // ignore
      }
      wsPingTimerRef.current = window.setInterval(() => {
        if (ws.readyState === WebSocket.OPEN) {
          lastPingSentAt = performance.now();
          try {
            ws.send(JSON.stringify({ type: 'ping' }));
          } catch {
            // ignore
          }
        }
      }, 25000);
    };

    ws.onmessage = (ev) => {
      try {
        const data = JSON.parse(String(ev.data)) as SyncEnvelopeDto & { type?: string };
        if (data.type === 'pong') {
          lastSyncActivityAtRef.current = Date.now();
          const ms = lastPingSentAt > 0 ? Math.max(1, Math.round(performance.now() - lastPingSentAt)) : 12;
          setConnectionBadge({ kind: 'connected', latencyMs: ms });
          return;
        }
        if (data.type === 'sync') {
          lastSyncActivityAtRef.current = Date.now();
          reconnectAttemptRef.current = 0;
          handleEnvelope(data);
        }
      } catch {
        // ignore invalid frames
      }
    };

    ws.onclose = () => {
      if (wsPingTimerRef.current) {
        window.clearInterval(wsPingTimerRef.current);
        wsPingTimerRef.current = null;
      }
      if (!mountedRef.current || !endpointRef.current) return;
      setConnectionBadge({ kind: 'reconnecting', reason: 'Đang tự kết nối lại...' });
      const schedule = [1200, 2500, 5000, 10000];
      const idx = Math.min(reconnectAttemptRef.current, schedule.length - 1);
      reconnectAttemptRef.current = Math.min(reconnectAttemptRef.current + 1, schedule.length);
      const delay = schedule[idx] + Math.floor(Math.random() * 400);
      wsReconnectTimerRef.current = window.setTimeout(async () => {
        if (!mountedRef.current || !endpointRef.current) return;
        await fetchDeltaCatchUp(false);
        startWebSocket();
      }, delay);
    };

    ws.onerror = () => {
      // onclose will trigger reconnect + BTUN1 auto-discovery
    };
  }, [fetchDeltaCatchUp, handleEnvelope, stopWebSocket]);

  const forceFullRefresh = useCallback(async () => {
    if (!endpointRef.current) {
      setShowPairingSheet(true);
      return;
    }
    reconnectAttemptRef.current = 0;
    const ok = await fetchDeltaCatchUp(true);
    if (!ok && isCloudflareEndpoint(endpointRef.current)) {
      const updated = await refreshDiscovery(true);
      if (updated) await fetchDeltaCatchUp(true, true);
    }
    if (!wsRef.current || wsRef.current.readyState !== WebSocket.OPEN) {
      startWebSocket();
    }
  }, [fetchDeltaCatchUp, refreshDiscovery, startWebSocket]);

  const pairWithPC = useCallback(
    async (params: PairParams): Promise<boolean> => {
      const busyKey = 'pair_pc';
      setBusyKeys((prev) => new Set(prev).add(busyKey));
      try {
        let host = params.host.trim();
        let port = params.port;
        let scheme = (params.scheme || 'http').toLowerCase();
        let mode = (params.mode || 'tailscale').toLowerCase();
        let pin = params.pin.replace(/-/g, '').trim();
        let nonce = (params.nonce || '').trim();
        let tunnelKey = (params.tunnelKey || '').trim();

        const parsed = parsePairingInput(host);
        if (parsed) {
          host = parsed.host;
          port = parsed.port;
          scheme = parsed.scheme;
          mode = parsed.mode;
          if (!pin) pin = parsed.pin;
          if (!nonce) nonce = parsed.nonce;
          if (!tunnelKey) tunnelKey = parsed.tunnelKey;
        } else if (/^https:\/\//i.test(host)) {
          scheme = 'https';
          host = host.replace(/^https:\/\//i, '').split('/')[0].trim();
          if (port === 47821 || port <= 0) port = 443;
          if (host.toLowerCase().endsWith('.trycloudflare.com')) mode = 'cloudflare';
        } else if (/^http:\/\//i.test(host)) {
          scheme = 'http';
          host = host.replace(/^http:\/\//i, '').split('/')[0].trim();
        } else if (host.toLowerCase().endsWith('.trycloudflare.com')) {
          scheme = 'https';
          mode = 'cloudflare';
          port = 443;
        }

        if (!host || pin.length !== 6) {
          showToast('Vui lòng nhập đúng địa chỉ PC và mã PIN 6 chữ số.', 'amber');
          return false;
        }

        const baseUrl =
          scheme === 'https' && (port === 443 || port <= 0)
            ? `https://${host}/api/v1/pair`
            : `${scheme}://${host}:${port}/api/v1/pair`;

        const headers: Record<string, string> = { 'Content-Type': 'application/json' };
        if (tunnelKey) headers['X-Bridge-Tunnel-Key'] = tunnelKey;

        const t0 = performance.now();
        const res = await fetch(baseUrl, {
          method: 'POST',
          headers,
          body: JSON.stringify({
            nonce,
            pin,
            device_name:
              typeof window !== 'undefined' && window.innerWidth >= 1024
                ? 'Desktop · Web'
                : 'Mobile · Web PWA',
          }),
        });
        const latency = Math.max(1, Math.round(performance.now() - t0));
        const ct = res.headers.get('content-type') ?? '';
        if (isGatewayErrorStatus(res.status, ct)) {
          showToast(`Cloudflare Tunnel tạm ngắt hoặc sai khóa (HTTP ${res.status}). Hãy tạo mã QR mới trên PC.`, 'red');
          return false;
        }
        const data = (await res.json()) as Record<string, unknown>;
        if (!res.ok || !data.ok || typeof data.token !== 'string' || !data.token) {
          showToast(String(data.message || data.error || `Ghép đôi thất bại (HTTP ${res.status}).`), 'red');
          return false;
        }

        const useCf =
          mode === 'cloudflare' ||
          scheme === 'https' ||
          String(data.public_scheme ?? '').toLowerCase() === 'https' ||
          host.toLowerCase().endsWith('.trycloudflare.com');
        const finalHost = useCf
          ? (host === '127.0.0.1' || host.toLowerCase() === 'localhost') && typeof data.public_host === 'string' && data.public_host
            ? data.public_host
            : host
          : host !== '127.0.0.1' && host.toLowerCase() !== 'localhost'
          ? host
          : typeof data.tailscale_ip === 'string' && data.tailscale_ip
          ? data.tailscale_ip
          : host;
        const cfg: PairedEndpointConfig = {
          host: finalHost,
          port: useCf ? 443 : Number(data.port) || port,
          token: data.token,
          deviceId: String(data.device_id ?? genUuid()),
          pcName: String(data.pc_name ?? 'Windows PC'),
          ntfyServer: String(data.ntfy_server ?? 'https://ntfy.sh'),
          ntfyTopic: String(data.ntfy_topic ?? ''),
          serverBootId: typeof data.server_boot_id === 'string' ? data.server_boot_id : undefined,
          mode: useCf ? 'cloudflare' : 'tailscale',
          scheme: useCf ? 'https' : 'http',
          tunnelKey: (typeof data.tunnel_key === 'string' && data.tunnel_key) ? data.tunnel_key : tunnelKey,
          discoveryTopic: String(data.discovery_topic ?? ''),
          discoveryServer: String(data.discovery_server ?? data.ntfy_server ?? 'https://ntfy.sh'),
        };

        endpointRef.current = cfg;
        setEndpoint(cfg);
        saveStoredEndpoint(cfg);
        stateRef.current = EMPTY_STATE;
        setState(EMPTY_STATE);
        setExpandedMessages({});
        setExpandedTurnReports({});
        lastSeqRef.current = 0;
        setLastSeqId(0);
        bootIdRef.current = cfg.serverBootId ?? '';
        setServerBootId(bootIdRef.current);
        reconnectAttemptRef.current = 0;
        setShowPairingSheet(false);

        if (data.state && typeof data.state === 'object') {
          applyIncomingState(
            data.state as Partial<MobileSyncStateDto>,
            Number(data.seq_id) || 0,
            cfg.serverBootId,
            true,
          );
          setConnectionBadge({ kind: 'connected', latencyMs: latency });
          showToast(
            `Đã ghép đôi bảo mật với ${cfg.pcName} qua ${useCf ? 'Cloudflare Tunnel (không cần VPN)' : 'Tailscale'}!`,
            'green',
          );
        } else {
          showToast(`Đã ghép đôi với ${cfg.pcName}. Đang đồng bộ...`, 'blue');
          await fetchDeltaCatchUp(true);
        }
        startWebSocket();
        return true;
      } catch (err) {
        showToast(
          `Không kết nối được PC (${err instanceof Error ? err.message : 'Lỗi mạng'}). Kiểm tra Bridge PC & Internet.`,
          'red',
        );
        return false;
      } finally {
        setBusyKeys((prev) => {
          const next = new Set(prev);
          next.delete(busyKey);
          return next;
        });
      }
    },
    [applyIncomingState, fetchDeltaCatchUp, showToast, startWebSocket],
  );

  const loginWithPassword = useCallback(
    async (params: {
      pcId: string;
      password: string;
      directHost?: string;
      ntfyServer?: string;
    }): Promise<boolean> => {
      const busyKey = 'pair_pc';
      setBusyKeys((prev) => new Set(prev).add(busyKey));
      try {
        const derived = await deriveWebPasswordKeys(params.pcId, params.password);
        const ntfySrv = (params.ntfyServer || 'https://ntfy.sh').replace(/\/+$/, '').trim();
        let host = (params.directHost || '').trim();
        let scheme: 'https' | 'http' = 'https';
        let port = 443;
        let mode: 'cloudflare' | 'tailscale' = 'cloudflare';

        if (host) {
          if (/^https:\/\//i.test(host)) {
            scheme = 'https';
            host = host.replace(/^https:\/\//i, '').split('/')[0].trim();
            port = 443;
            mode = 'cloudflare';
          } else if (/^http:\/\//i.test(host)) {
            scheme = 'http';
            const stripped = host.replace(/^http:\/\//i, '').split('/')[0].trim();
            const [h, p] = stripped.split(':');
            host = h;
            port = Number(p) || 47821;
            mode = 'tailscale';
          } else if (host.includes(':')) {
            const [h, p] = host.split(':');
            host = h;
            port = Number(p) || 47821;
            scheme = 'http';
            mode = 'tailscale';
          } else if (!host.toLowerCase().endsWith('.trycloudflare.com')) {
            scheme = 'http';
            port = 47821;
            mode = 'tailscale';
          }
        } else {
          // Auto-discover latest Cloudflare Quick Tunnel URL via password-derived BTUN1 topic
          const discController = new AbortController();
          const discTimer = window.setTimeout(() => discController.abort(), 9000);
          const discRes = await fetch(
            `${ntfySrv}/${encodeURIComponent(derived.passTopic)}/json?poll=1&since=48h`,
            { signal: discController.signal, cache: 'no-store' },
          );
          window.clearTimeout(discTimer);
          if (!discRes.ok) {
            showToast(`Không dò được tín hiệu từ ntfy (HTTP ${discRes.status}). Hãy thử lại.`, 'red');
            return false;
          }
          const rawText = await discRes.text();
          let newest: ReturnType<typeof decryptDiscoveryRecord> = null;
          for (const line of rawText.split(/\r?\n/)) {
            if (!line.trim()) continue;
            try {
              const obj = JSON.parse(line) as { message?: string };
              if (typeof obj.message === 'string' && obj.message.startsWith('BTUN1.')) {
                const rec = decryptDiscoveryRecord(derived.passBtunKey, obj.message);
                if (rec && (!newest || rec.ts >= newest.ts)) {
                  newest = rec;
                }
              }
            } catch {
              // ignore malformed lines
            }
          }
          if (!newest) {
            showToast(
              'Không tìm thấy tín hiệu từ PC — kiểm tra đúng Mã PC + Mật khẩu và đảm bảo Bridge PC đang bật Kết nối.',
              'amber',
            );
            return false;
          }
          host = newest.host;
          scheme = newest.scheme === 'http' ? 'http' : 'https';
          port = newest.port > 0 ? newest.port : 443;
          mode = 'cloudflare';
        }

        const baseUrl =
          scheme === 'https' && (port === 443 || port <= 0)
            ? `https://${host}/api/v1/pair`
            : `${scheme}://${host}:${port}/api/v1/pair`;

        const t0 = performance.now();
        const res = await fetch(baseUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Bridge-Tunnel-Key': derived.passBtunKey,
          },
          body: JSON.stringify({
            auth_mode: 'password',
            pc_id: derived.pcId,
            auth_proof: derived.passAuthProof,
            device_name:
              typeof window !== 'undefined' && window.innerWidth >= 1024
                ? 'Desktop · Web'
                : 'Mobile · Web PWA',
          }),
        });
        const latency = Math.max(1, Math.round(performance.now() - t0));
        const ct = res.headers.get('content-type') ?? '';
        if (isGatewayErrorStatus(res.status, ct)) {
          showToast(`Cloudflare Tunnel đang ngắt tạm thời (HTTP ${res.status}). Kiểm tra Bridge PC đang chạy.`, 'red');
          return false;
        }
        const data = (await res.json()) as Record<string, unknown>;
        if (!res.ok || !data.ok || typeof data.token !== 'string' || !data.token) {
          showToast(String(data.message || data.error || `Đăng nhập thất bại (HTTP ${res.status}).`), 'red');
          return false;
        }

        try {
          localStorage.setItem('bridge_v2_last_pc_id', derived.pcId);
        } catch {
          // ignore storage quota errors
        }

        const useCf =
          mode === 'cloudflare' ||
          scheme === 'https' ||
          String(data.public_scheme ?? '').toLowerCase() === 'https' ||
          host.toLowerCase().endsWith('.trycloudflare.com');
        const cfg: PairedEndpointConfig = {
          host,
          port: useCf ? 443 : Number(data.port) || port,
          token: data.token,
          deviceId: String(data.device_id ?? genUuid()),
          pcName: String(data.pc_name ?? 'Windows PC'),
          ntfyServer: String(data.ntfy_server ?? ntfySrv),
          ntfyTopic: String(data.ntfy_topic ?? ''),
          serverBootId: typeof data.server_boot_id === 'string' ? data.server_boot_id : undefined,
          mode: useCf ? 'cloudflare' : 'tailscale',
          scheme: useCf ? 'https' : 'http',
          tunnelKey: typeof data.tunnel_key === 'string' ? data.tunnel_key : '',
          discoveryTopic: String(data.discovery_topic ?? ''),
          discoveryServer: String(data.discovery_server ?? data.ntfy_server ?? ntfySrv),
        };

        endpointRef.current = cfg;
        setEndpoint(cfg);
        saveStoredEndpoint(cfg);
        stateRef.current = EMPTY_STATE;
        setState(EMPTY_STATE);
        setExpandedMessages({});
        setExpandedTurnReports({});
        lastSeqRef.current = 0;
        setLastSeqId(0);
        bootIdRef.current = cfg.serverBootId ?? '';
        setServerBootId(bootIdRef.current);
        reconnectAttemptRef.current = 0;
        setShowPairingSheet(false);

        if (data.state && typeof data.state === 'object') {
          applyIncomingState(
            data.state as Partial<MobileSyncStateDto>,
            Number(data.seq_id) || 0,
            cfg.serverBootId,
            true,
          );
          setConnectionBadge({ kind: 'connected', latencyMs: latency });
          showToast(`Đã đăng nhập thành công vào ${cfg.pcName}!`, 'green');
        } else {
          showToast(`Đã đăng nhập vào ${cfg.pcName}. Đang đồng bộ...`, 'blue');
          await fetchDeltaCatchUp(true);
        }
        startWebSocket();
        return true;
      } catch (err) {
        showToast(
          err instanceof Error ? err.message : 'Không kết nối được PC. Kiểm tra Internet & Bridge PC.',
          'red',
        );
        return false;
      } finally {
        setBusyKeys((prev) => {
          const next = new Set(prev);
          next.delete(busyKey);
          return next;
        });
      }
    },
    [applyIncomingState, fetchDeltaCatchUp, showToast, startWebSocket],
  );

function humanizeCommandError(raw: string): string {
  const txt = (raw || '').trim();
  if (!txt) return 'Thao tác không thành công.';
  if (txt.includes('HG-06') && txt.includes('đã được lưu')) {
    return 'Phạm vi tệp mở rộng đã được lưu. Hãy bấm "Chạy tiếp bước này" để đặc vụ tiếp tục.';
  }
  return txt
    .replace(/^HG-\d+\s*:\s*/i, '')
    .replace(/'Chạy bước sửa'/g, '"Chạy tiếp bước này"');
}

  const dispatchCommand = useCallback(
    async (
      busyKey: string,
      action: string,
      payload: Record<string, unknown> = {},
      opts?: {
        successToast?: string;
        suppressErrorToast?: boolean | ((errMsg: string) => boolean);
        onError?: (err: string) => void;
        onResponse?: (resp: CommandResponseDto) => void;
      },
      isRetry = false,
    ): Promise<void> => {
      const ep = endpointRef.current;
      if (!ep) {
        setShowPairingSheet(true);
        showToast('Chưa ghép đôi với máy tính PC.', 'amber');
        return;
      }
      const isReadOnly = READONLY_ACTIONS.has(action);
      if (badgeRef.current.kind !== 'connected' && !isReadOnly) {
        showToast('Mất kết nối với Bridge PC — tạm khóa thao tác ghi an toàn.', 'amber');
        opts?.onError?.('Mất kết nối với Bridge PC');
        return;
      }

      setBusyKeys((prev) => {
        const next = new Set(prev);
        next.add(busyKey);
        return next;
      });
      const actionId = retryActionIdsRef.current[busyKey] ?? genUuid();
      retryActionIdsRef.current[busyKey] = actionId;
      const domain = inferDomain(action, payload);
      const expectedRev = isReadOnly ? undefined : stateRef.current.domain_revisions?.[domain];

      try {
        const t0 = performance.now();
        const res = await fetch(`${httpBaseUrl(ep)}/api/v1/command`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            ...applyAuthHeaders(ep),
          },
          body: JSON.stringify({
            client_action_id: actionId,
            action,
            payload,
            domain: isReadOnly ? undefined : domain,
            expected_revision: expectedRev,
          }),
        });
        const latency = Math.max(1, Math.round(performance.now() - t0));
        const ct = res.headers.get('content-type') ?? '';

        if (res.status === 401) {
          delete retryActionIdsRef.current[busyKey];
          unpairLocal();
          showToast('Thiết bị đã bị thu hồi quyền truy cập từ PC.', 'red');
          return;
        }

        if (!isRetry && isCloudflareEndpoint(ep) && (isGatewayErrorStatus(res.status, ct) || res.status === 404)) {
          const found = await refreshDiscovery(true);
          if (found) {
            return dispatchCommand(busyKey, action, payload, opts, true);
          }
        }

        const decoded = (await res.json()) as CommandResponseDto;
        delete retryActionIdsRef.current[busyKey];

        if (
          res.status === 409 ||
          decoded.data?.code === 'REVISION_CONFLICT' ||
          decoded.data?.error_code === 'REVISION_CONFLICT'
        ) {
          if (decoded.state) {
            applyIncomingState(decoded.state, decoded.seq_id ?? decoded.state.seq_id, decoded.server_boot_id, true);
          }
          if (!isRetry && RETRYABLE_ACTIONS.has(action)) {
            return dispatchCommand(busyKey, action, payload, opts, true);
          }
          const msg = decoded.error || decoded.message || 'Xung đột phiên bản dữ liệu — đã đồng bộ lại bản mới nhất.';
          showToast(msg, 'amber');
          opts?.onError?.(msg);
          return;
        }

        if (decoded.state) {
          applyIncomingState(decoded.state, decoded.seq_id ?? decoded.state.seq_id, decoded.server_boot_id, true);
          setConnectionBadge({ kind: 'connected', latencyMs: latency });
        }

        if (decoded.ok) {
          if (!isReadOnly) {
            lastCommandAtRef.current = Date.now();
          }
          if (!decoded.state && !isReadOnly) {
            void fetchDeltaCatchUp(false);
          }
          const msg = opts?.successToast !== undefined ? opts.successToast : decoded.message;
          if (msg) showToast(msg, 'green');
          opts?.onResponse?.(decoded);
        } else {
          const errMsg = decoded.error || decoded.message || 'Thao tác không thành công.';
          const shouldSuppress =
            typeof opts?.suppressErrorToast === 'function'
              ? opts.suppressErrorToast(errMsg)
              : Boolean(opts?.suppressErrorToast);
          if (!shouldSuppress) {
            showToast(humanizeCommandError(errMsg), 'red');
          }
          opts?.onError?.(errMsg);
        }
      } catch (err) {
        if (!isRetry && isCloudflareEndpoint(ep)) {
          const found = await refreshDiscovery(false);
          if (found) {
            return dispatchCommand(busyKey, action, payload, opts, true);
          }
        }
        const errMsg = `Lỗi mạng tới PC: ${err instanceof Error ? err.message : 'Không phản hồi'}`;
        showToast(errMsg, 'red');
        opts?.onError?.(errMsg);
      } finally {
        setBusyKeys((prev) => {
          const next = new Set(prev);
          next.delete(busyKey);
          return next;
        });
      }
    },
    [applyAuthHeaders, applyIncomingState, fetchDeltaCatchUp, refreshDiscovery, showToast, unpairLocal],
  );

  const revokeAndUnpair = useCallback(async () => {
    const ep = endpointRef.current;
    if (ep) {
      try {
        await fetch(`${httpBaseUrl(ep)}/api/v1/command`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', ...applyAuthHeaders(ep) },
          body: JSON.stringify({ client_action_id: genUuid(), action: 'revoke_self_device', payload: {} }),
        });
      } catch {
        // ignore network errors on unpair
      }
    }
    unpairLocal();
  }, [applyAuthHeaders, unpairLocal]);

  const navigateToWorkflowStep = useCallback((taskId: string) => {
    const tid = taskId.trim();
    if (!tid) return;
    setPendingFocusTaskId(tid);
    setViewedWorkflowId(tid);
    setSelectedTab(1);
  }, []);

  const navigateToPlanCard = useCallback((planUid: string) => {
    const pid = planUid.trim();
    if (!pid) return;
    setPendingFocusPlanUid(pid);
    setSelectedChannel('group');
    setInteractionOpenChannel('group');
    setSelectedTab(0);
  }, []);

  const navigateToOrchestratorHistory = useCallback((slotId: string) => {
    const sid = slotId.trim().toLowerCase() || 'carbon_orchestrator';
    setSelectedChannel(sid);
    setInteractionOpenChannel(sid);
    setSelectedTab(0);
  }, []);

  const openBanner = useCallback(
    (b: NotificationBannerPayload) => {
      dismissBanner();
      if (b.notificationItemId) {
        setNotifications((prev) => {
          const next = prev.map((i) => (i.id === b.notificationItemId ? { ...i, isRead: true } : i));
          notifRef.current = next;
          saveStoredNotifications(next);
          return next;
        });
      }
      if (b.variant === 'coalescedReconnect') {
        setShowNotifSheet(true);
        return;
      }
      if (b.targetPlanUid) {
        navigateToPlanCard(b.targetPlanUid);
      } else if (b.targetTaskId) {
        navigateToWorkflowStep(b.targetTaskId);
      } else if (b.targetPage >= 0 && b.targetPage <= 4) {
        setSelectedTab(b.targetPage);
        if (b.targetPage === 0) {
          const ch = b.targetSlot >= 0 && b.targetSlot < SLOT_INDEX_IDS.length ? SLOT_INDEX_IDS[b.targetSlot] : 'group';
          setSelectedChannel(ch);
          setInteractionOpenChannel(ch);
        }
      } else {
        setShowNotifSheet(true);
      }
    },
    [dismissBanner, navigateToPlanCard, navigateToWorkflowStep],
  );

  const fetchFullMessage = useCallback(
    (slotId: string, messageUid: string, messageId: number) => {
      if (!messageUid || loadingMessageUids[messageUid]) return;
      setLoadingMessageUids((prev) => ({ ...prev, [messageUid]: true }));
      void dispatchCommand(
        `full_msg_${messageUid}`,
        'read_full_message',
        { slot_id: slotId, message_uid: messageUid, message_id: messageId },
        {
          successToast: '',
          onError: () => setLoadingMessageUids((prev) => ({ ...prev, [messageUid]: false })),
          onResponse: (resp) => {
            setLoadingMessageUids((prev) => ({ ...prev, [messageUid]: false }));
            const body = typeof resp.data?.body === 'string' ? resp.data.body : '';
            const translatedVi = typeof resp.data?.translated_vi === 'string' ? resp.data.translated_vi : '';
            if (body) {
              setExpandedMessages((prev) => ({ ...prev, [messageUid]: { body, translatedVi } }));
            }
          },
        },
      );
    },
    [dispatchCommand, loadingMessageUids],
  );

  const fetchFullTurnReport = useCallback(
    (taskId: string, turnId: string) => {
      if (!turnId || loadingTurnIds[turnId]) return;
      setLoadingTurnIds((prev) => ({ ...prev, [turnId]: true }));
      void dispatchCommand(
        `full_turn_${turnId}`,
        'read_full_turn_report',
        { task_id: taskId, turn_id: turnId },
        {
          successToast: '',
          onError: () => setLoadingTurnIds((prev) => ({ ...prev, [turnId]: false })),
          onResponse: (resp) => {
            setLoadingTurnIds((prev) => ({ ...prev, [turnId]: false }));
            const report = typeof resp.data?.report_text === 'string' ? resp.data.report_text : '';
            const translatedVi = typeof resp.data?.translated_report_vi === 'string' ? resp.data.translated_report_vi : '';
            const prompt = typeof resp.data?.prompt_text === 'string' ? resp.data.prompt_text : '';
            if (report || prompt) {
              setExpandedTurnReports((prev) => ({ ...prev, [turnId]: { report, translatedVi, prompt } }));
            }
          },
        },
      );
    },
    [dispatchCommand, loadingTurnIds],
  );

  const stepAttachmentAuthUrl = useCallback((att: MobileStepAttachmentDto): string | null => {
    const ep = endpointRef.current;
    if (!ep || !att.download_url) return null;
    const sep = att.download_url.includes('?') ? '&' : '?';
    const tkPart = ep.tunnelKey ? `&tk=${encodeURIComponent(ep.tunnelKey.trim())}` : '';
    return `${httpBaseUrl(ep)}${att.download_url}${sep}token=${encodeURIComponent(ep.token)}${tkPart}`;
  }, []);

  const fetchAttachmentBlob = useCallback(
    async (att: MobileStepAttachmentDto): Promise<{ blob: Blob; url: string } | null> => {
      const ep = endpointRef.current;
      const fullUrl = stepAttachmentAuthUrl(att);
      if (!ep || !fullUrl) return null;
      const cacheKey = `${httpBaseUrl(ep)}${att.download_url}`;
      const hit = blobCacheRef.current.get(cacheKey);
      if (hit) return hit;
      try {
        const res = await fetch(fullUrl, { headers: applyAuthHeaders(ep) });
        if (!res.ok) return null;
        const blob = await res.blob();
        const url = URL.createObjectURL(blob);
        if (blobCacheRef.current.size > 30) {
          const firstKey = blobCacheRef.current.keys().next().value;
          if (firstKey) {
            const old = blobCacheRef.current.get(firstKey);
            if (old) URL.revokeObjectURL(old.url);
            blobCacheRef.current.delete(firstKey);
          }
        }
        const entry = { blob, url };
        blobCacheRef.current.set(cacheKey, entry);
        return entry;
      } catch {
        return null;
      }
    },
    [applyAuthHeaders, stepAttachmentAuthUrl],
  );

  const uploadChatImage = useCallback(
    async (
      blob: Blob,
      fileName: string,
      mimeType: string,
    ): Promise<import('./types').MobileChatImageDto> => {
      const ep = endpointRef.current;
      if (!ep) {
        throw new Error('Chưa kết nối PC để tải ảnh lên.');
      }
      const url = `${httpBaseUrl(ep)}/api/v1/chat-image?name=${encodeURIComponent(fileName || 'image.jpg')}`;
      const res = await fetch(url, {
        method: 'POST',
        headers: {
          ...applyAuthHeaders(ep),
          'Content-Type': mimeType || 'application/octet-stream',
        },
        body: blob,
      });
      const json = (await res.json().catch(() => ({}))) as {
        ok?: boolean;
        image_id?: string;
        file_name?: string;
        mime_type?: string;
        download_url?: string;
        message?: string;
      };
      if (!res.ok || !json.ok || !json.image_id) {
        throw new Error(json.message || `Tải ảnh thất bại (HTTP ${res.status}).`);
      }
      return {
        image_id: json.image_id,
        file_name: json.file_name || fileName || json.image_id,
        mime_type: json.mime_type || mimeType || 'image/jpeg',
        download_url: json.download_url || `/api/v1/chat-image?id=${json.image_id}`,
      };
    },
    [applyAuthHeaders],
  );

  const fetchChatImageBlob = useCallback(
    async (
      img: import('./types').MobileChatImageDto,
    ): Promise<{ blob: Blob; url: string } | null> => {
      const ep = endpointRef.current;
      if (!ep || !img.download_url) return null;
      const sep = img.download_url.includes('?') ? '&' : '?';
      const tkPart = ep.tunnelKey ? `&tk=${encodeURIComponent(ep.tunnelKey.trim())}` : '';
      const fullUrl = `${httpBaseUrl(ep)}${img.download_url}${sep}token=${encodeURIComponent(ep.token)}${tkPart}`;
      const cacheKey = `${httpBaseUrl(ep)}${img.download_url}`;
      const hit = blobCacheRef.current.get(cacheKey);
      if (hit) return hit;
      try {
        const res = await fetch(fullUrl, { headers: applyAuthHeaders(ep) });
        if (!res.ok) return null;
        const blob = await res.blob();
        const url = URL.createObjectURL(blob);
        if (blobCacheRef.current.size > 40) {
          const firstKey = blobCacheRef.current.keys().next().value;
          if (firstKey) {
            const old = blobCacheRef.current.get(firstKey);
            if (old) URL.revokeObjectURL(old.url);
            blobCacheRef.current.delete(firstKey);
          }
        }
        const entry = { blob, url };
        blobCacheRef.current.set(cacheKey, entry);
        return entry;
      } catch {
        return null;
      }
    },
    [applyAuthHeaders],
  );

  // URL Deep-Link Handler (ntfy lock-screen taps -> ?page=...&slot=...&task=...&plan=...&pair=...)
  useEffect(() => {
    const applyDeepLink = () => {
      const params = new URLSearchParams(window.location.search);
      const pairRaw = params.get('pair');
      if (pairRaw) {
        const parsed = parsePairingInput(pairRaw);
        if (parsed) {
          setShowPairingSheet(true);
          void pairWithPC(parsed);
        }
        return;
      }
      const pageStr = params.get('page');
      const taskParam = params.get('task');
      const planParam = params.get('plan');
      const slotStr = params.get('slot');
      if (taskParam) {
        navigateToWorkflowStep(taskParam);
      } else if (planParam) {
        navigateToPlanCard(planParam);
      } else if (pageStr !== null) {
        const p = parseInt(pageStr, 10);
        if (p >= 0 && p <= 4) {
          setSelectedTab(p);
          if (p === 0 && slotStr !== null) {
            const idx = parseInt(slotStr, 10);
            const ch = idx >= 0 && idx < SLOT_INDEX_IDS.length ? SLOT_INDEX_IDS[idx] : 'group';
            setSelectedChannel(ch);
            setInteractionOpenChannel(ch);
          }
        }
      }
    };
    applyDeepLink();
    window.addEventListener('popstate', applyDeepLink);
    return () => window.removeEventListener('popstate', applyDeepLink);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Boot connection & foreground resume
  useEffect(() => {
    mountedRef.current = true;
    if (endpointRef.current) {
      void fetchDeltaCatchUp(false).then(() => {
        if (mountedRef.current) startWebSocket();
      });
    }
    let lastUserInputAt = 0;
    const markUserInput = () => {
      lastUserInputAt = Date.now();
    };
    const sendPresenceHeartbeat = (override?: { visible?: boolean; focused?: boolean }) => {
      if (!mountedRef.current || !endpointRef.current) return;
      const visible = override?.visible ?? (document.visibilityState === 'visible');
      const focused =
        override?.focused ?? (typeof document.hasFocus === 'function' ? document.hasFocus() : false);
      const payload = {
        type: 'presence',
        surface: 'web',
        visible,
        focused,
        last_input_ms: lastUserInputAt,
      };
      if (wsRef.current && wsRef.current.readyState === WebSocket.OPEN) {
        try {
          wsRef.current.send(JSON.stringify(payload));
          return;
        } catch {
          // fallback to HTTP below
        }
      }
      const ep = endpointRef.current;
      if (!ep?.token) return;
      const scheme = ep.scheme || 'http';
      const base =
        scheme === 'https' && (ep.port === 443 || ep.port <= 0)
          ? `https://${ep.host}`
          : `${scheme}://${ep.host}:${ep.port}`;
      const hdrs: Record<string, string> = {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${ep.token}`,
      };
      if (ep.tunnelKey) hdrs['X-Bridge-Tunnel-Key'] = ep.tunnelKey;
      void fetch(`${base}/api/v1/presence`, {
        method: 'POST',
        headers: hdrs,
        body: JSON.stringify(payload),
      }).catch(() => {});
    };
    const presenceTimer = window.setInterval(sendPresenceHeartbeat, 8000);
    const onVis = () => {
      sendPresenceHeartbeat();
      if (document.visibilityState === 'visible' && endpointRef.current) {
        reconnectAttemptRef.current = 0;
        void fetchDeltaCatchUp(false);
        if (!wsRef.current || wsRef.current.readyState !== WebSocket.OPEN) {
          startWebSocket();
        }
      }
    };
    const onOnline = () => {
      if (endpointRef.current) {
        reconnectAttemptRef.current = 0;
        void fetchDeltaCatchUp(false);
        startWebSocket();
      }
    };
    const watchdogTimer = window.setInterval(() => {
      if (!mountedRef.current || !endpointRef.current) return;
      if (document.visibilityState === 'hidden') return;
      const now = Date.now();
      const s = stateRef.current;
      const wsOpen = wsRef.current?.readyState === WebSocket.OPEN;
      const wsClosed = !wsRef.current || wsRef.current.readyState === WebSocket.CLOSED;
      const recentCmd = now - lastCommandAtRef.current < 8000;
      const slotsBusy = s.slots.some(
        (sl) =>
          sl.is_busy ||
          sl.is_cancelling ||
          sl.is_connecting ||
          sl.history_loading ||
          sl.messages.some((m) => m.streaming || m.is_translating),
      );
      const groupBusy = s.group_messages.some((m) => m.streaming || m.is_translating);
      const wfBusy =
        Boolean(s.workflows.action_busy) ||
        s.workflows.control_state === 'running' ||
        s.workflows.workflow_acceptance?.status === 'running' ||
        s.workflows.original_steps.some(
          (st) =>
            st.step_analysis?.status === 'loading' ||
            st.turns.some((t) => t.is_translating || t.turn_analysis?.status === 'loading'),
        );
      const metaBusy = Boolean(s.quotas.refreshing);
      const hasActiveAsyncWork = recentCmd || slotsBusy || groupBusy || wfBusy || metaBusy || !wsOpen;

      if (hasActiveAsyncWork) {
        if (now - lastSyncActivityAtRef.current >= 1700) {
          void fetchDeltaCatchUp(false);
        }
        if (wsClosed && !wsReconnectTimerRef.current) {
          startWebSocket();
        }
      } else if (now - lastSyncActivityAtRef.current >= 32000) {
        // Guard against half-open / silently dropped Cloudflare Quick Tunnel sockets
        void fetchDeltaCatchUp(false);
        startWebSocket();
      }
    }, 1800);
    const onBlur = () => {
      sendPresenceHeartbeat({ focused: false });
    };
    const onPageHide = () => {
      sendPresenceHeartbeat({ visible: false, focused: false });
    };
    document.addEventListener('visibilitychange', onVis);
    window.addEventListener('focus', onVis);
    window.addEventListener('blur', onBlur);
    window.addEventListener('pagehide', onPageHide);
    window.addEventListener('pageshow', onVis);
    window.addEventListener('online', onOnline);
    window.addEventListener('pointerdown', markUserInput, { passive: true });
    window.addEventListener('keydown', markUserInput, { passive: true });
    return () => {
      mountedRef.current = false;
      window.clearInterval(watchdogTimer);
      window.clearInterval(presenceTimer);
      document.removeEventListener('visibilitychange', onVis);
      window.removeEventListener('focus', onVis);
      window.removeEventListener('blur', onBlur);
      window.removeEventListener('pagehide', onPageHide);
      window.removeEventListener('pageshow', onVis);
      window.removeEventListener('online', onOnline);
      window.removeEventListener('pointerdown', markUserInput);
      window.removeEventListener('keydown', markUserInput);
      stopWebSocket();
      if (toastTimerRef.current) window.clearTimeout(toastTimerRef.current);
      if (copyKeyTimerRef.current) window.clearTimeout(copyKeyTimerRef.current);
      if (bannerTimerRef.current) window.clearTimeout(bannerTimerRef.current);
    };
  }, [fetchDeltaCatchUp, startWebSocket, stopWebSocket]);

  const unreadCount = useMemo(() => notifications.filter((n) => !n.isRead).length, [notifications]);
  const pendingActionCount = useMemo(
    () => notifications.filter((n) => n.resolution === 'pendingAction').length,
    [notifications],
  );
  const hasCriticalUnread = useMemo(
    () => notifications.some((n) => !n.isRead && n.level === 'N4'),
    [notifications],
  );

  const value: BridgeStoreContextValue = {
    endpoint,
    state,
    connectionBadge,
    isConnectedToPc,
    lastSeqId,
    selectedTab,
    setSelectedTab,
    selectedChannel,
    setSelectedChannel,
    interactionOpenChannel,
    setInteractionOpenChannel,
    viewedWorkflowId,
    setViewedWorkflowId,
    selectedAgentSlotId,
    setSelectedAgentSlotId,
    selectedArtifactId,
    setSelectedArtifactId,
    selectedSettingsPage,
    setSelectedSettingsPage,
    openSettingsPage,
    copiedKey,
    chatMode,
    setChatMode,
    surveyTarget,
    setSurveyTarget,
    showPairingSheet,
    setShowPairingSheet,
    showProjectSheet,
    setShowProjectSheet,
    showNotifSheet,
    setShowNotifSheet,
    pendingFocusPlanUid,
    clearPendingFocusPlan: () => setPendingFocusPlanUid(''),
    pendingFocusTaskId,
    clearPendingFocusTask: () => setPendingFocusTaskId(''),
    getDraft: (ch) => drafts[ch] ?? '',
    setDraft: (ch, val) => setDrafts((prev) => ({ ...prev, [ch]: val })),
    isActionBusy: (key) => busyKeys.has(key),
    toast,
    dismissToast,
    showToast,
    copyText,
    notifications,
    unreadCount,
    pendingActionCount,
    hasCriticalUnread,
    notifPrefs,
    updateNotifPrefs: (patch) => {
      setNotifPrefs((prev) => {
        const next = { ...prev, ...patch };
        notifPrefsRef.current = next;
        saveStoredNotifPrefs(next);
        return next;
      });
    },
    resetNotifPrefs: () => {
      notifPrefsRef.current = DEFAULT_NOTIF_PREFS;
      setNotifPrefs(DEFAULT_NOTIF_PREFS);
      saveStoredNotifPrefs(DEFAULT_NOTIF_PREFS);
    },
    activeBanner,
    dismissBanner,
    openBanner,
    markNotifRead: (id) => {
      setNotifications((prev) => {
        const next = prev.map((i) => (i.id === id ? { ...i, isRead: true } : i));
        notifRef.current = next;
        saveStoredNotifications(next);
        return next;
      });
    },
    markAllNotifRead: () => {
      setNotifications((prev) => {
        const next = prev.map((i) => ({ ...i, isRead: true }));
        notifRef.current = next;
        saveStoredNotifications(next);
        return next;
      });
    },
    markNotifResolvedLocal: (id) => {
      setNotifications((prev) => {
        const next = prev.map((i) =>
          i.id === id
            ? {
                ...i,
                isRead: true,
                resolution: i.resolution === 'pendingAction' ? ('resolvedLocal' as const) : i.resolution,
                resolvedNote: 'Đã xử lý trên thiết bị này',
              }
            : i,
        );
        notifRef.current = next;
        saveStoredNotifications(next);
        return next;
      });
    },
    expandedMessages,
    loadingMessageUids,
    fetchFullMessage,
    expandedTurnReports,
    loadingTurnIds,
    fetchFullTurnReport,
    pairWithPC,
    loginWithPassword,
    revokeAndUnpair,
    unpairLocal,
    forceFullRefresh,
    refreshDiscovery,
    dispatchCommand,
    navigateToWorkflowStep,
    navigateToPlanCard,
    navigateToOrchestratorHistory,
    stepAttachmentAuthUrl,
    fetchAttachmentBlob,
    uploadChatImage,
    fetchChatImageBlob,
  };

  return <BridgeStoreContext.Provider value={value}>{children}</BridgeStoreContext.Provider>;
};

export function useBridgeStore(): BridgeStoreContextValue {
  const ctx = useContext(BridgeStoreContext);
  if (!ctx) throw new Error('useBridgeStore must be used inside BridgeStoreProvider');
  return ctx;
}

export { displayEndpoint };
