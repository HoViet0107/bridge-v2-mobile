export interface PairedEndpointConfig {
  host: string;
  port: number;
  token: string;
  deviceId: string;
  pcName: string;
  ntfyServer: string;
  ntfyTopic: string;
  serverBootId?: string;
  mode: 'cloudflare' | 'tailscale' | string;
  scheme: 'https' | 'http' | string;
  tunnelKey: string;
  discoveryTopic: string;
  discoveryServer: string;
}

export function isCloudflareEndpoint(ep: PairedEndpointConfig | null): boolean {
  if (!ep) return false;
  return ep.mode.toLowerCase() === 'cloudflare' || ep.scheme.toLowerCase() === 'https';
}

export function httpBaseUrl(ep: PairedEndpointConfig): string {
  const s = ep.scheme.toLowerCase();
  if (s === 'https') {
    if (ep.port === 443 || ep.port <= 0) return `https://${ep.host}`;
    return `https://${ep.host}:${ep.port}`;
  }
  return `http://${ep.host}:${ep.port}`;
}

export function wsBaseUrl(ep: PairedEndpointConfig): string {
  const s = ep.scheme.toLowerCase();
  if (s === 'https') {
    if (ep.port === 443 || ep.port <= 0) return `wss://${ep.host}`;
    return `wss://${ep.host}:${ep.port}`;
  }
  return `ws://${ep.host}:${ep.port}`;
}

export function displayEndpoint(ep: PairedEndpointConfig): string {
  if (ep.scheme.toLowerCase() === 'https') return `https://${ep.host}`;
  return `${ep.host}:${ep.port}`;
}

export type ConnectionBadgeState =
  | { kind: 'unpaired' }
  | { kind: 'connecting' }
  | { kind: 'connected'; latencyMs: number }
  | { kind: 'reconnecting'; reason: string };

export interface MobileNotificationPayloadDto {
  tone: string;
  title: string;
  body: string;
  target_page: number;
  target_slot: number;
  target_task_id?: string;
  target_turn_id?: string;
  target_plan_uid?: string;
  allow_sound_and_lockscreen?: boolean;
}

export interface MobileSyncEventDto {
  seq_id: number;
  timestamp_ms: number;
  kind: string;
  summary: string;
  tone: string;
  title: string;
  body: string;
  target_page: number;
  target_slot: number;
  target_task_id?: string;
  target_plan_uid?: string;
  allow_sound_and_lockscreen?: boolean;
  notification?: MobileNotificationPayloadDto | null;
}

export interface SyncEnvelopeDto {
  ok?: boolean;
  type?: string;
  server_boot_id?: string;
  up_to_date?: boolean;
  full_resync?: boolean;
  seq_id: number;
  events?: MobileSyncEventDto[];
  state?: MobileSyncStateDto | null;
}

export interface CommandResponseDto {
  ok: boolean;
  client_action_id?: string;
  message?: string;
  error?: string;
  server_boot_id?: string;
  seq_id?: number;
  artifact_content_md?: string;
  data?: Record<string, unknown>;
  state?: MobileSyncStateDto | null;
}

export interface MobileProjectDto {
  project_id: string;
  name: string;
  workspace_path: string;
  is_selected: boolean;
  status: string;
}

export interface MobileQuotasDto {
  codex_5h_pct: number;
  codex_wk_pct: number;
  codex_summary: string;
  agy_5h_pct: number;
  agy_wk_pct: number;
  agy_summary: string;
  refreshing: boolean;
}

export interface MobilePlanCardDto {
  plan_uid: string;
  title: string;
  objective: string;
  target_paths: string[];
  executor_slot: string;
  verifier_slot: string;
  created_at_label?: string;
  created_at_full_label?: string;
  display_title?: string;
  steps_summary: string[];
  is_valid: boolean;
  validation_warning: string;
  linked_task_id: string;
  is_approving: boolean;
  raw_plan_markdown: string;
  complexity?: string;
  risk_level?: string;
  acceptance_mode?: string;
  acceptance_scenario_vi?: string;
}

export interface MobileChatImageDto {
  image_id: string;
  file_name: string;
  mime_type: string;
  download_url: string;
}

export interface MobileChatMessageDto {
  id: number;
  message_uid: string;
  translation_key: string;
  slot_id: string;
  sender_kind: string;
  author: string;
  model_badge: string;
  meta: string;
  body: string;
  translated_vi: string;
  is_translating: boolean;
  translation_error: string;
  status: string;
  status_text: string;
  streaming: boolean;
  created_at_ms: number;
  plan_card?: MobilePlanCardDto | null;
  sent_time_label?: string;
  flowcard_code?: string;
  flowcard_step_title?: string;
  flowcard_turn_label?: string;
  flowcard_executed_at?: string;
  flowcard_result_at?: string;
  flowcard_task_id?: string;
  flowcard_turn_id?: string;
  flowcard_status_label?: string;
  flowcard_status_tone?: string;
  flowcard_missing_note?: string;
  is_long_report?: boolean;
  report_summary_headline?: string;
  report_summary_impact?: string;
  report_summary_action?: string;
  report_verdict_label?: string;
  report_verdict_tone?: string;
  body_truncated?: boolean;
  full_body_bytes?: number;
  images?: MobileChatImageDto[];
}

export interface MobileSlotDto {
  slot_id: string;
  slot_number: string;
  display_name: string;
  provider: string;
  connection_state: string;
  is_connected: boolean;
  is_connecting: boolean;
  is_busy: boolean;
  is_cancelling: boolean;
  operation_state: string;
  selected_session_id: string;
  selected_session_title: string;
  model_label: string;
  effort_label: string;
  role_label: string;
  current_assignment: string;
  error: string;
  pending_approval_count: number;
  needs_unknown_ack: boolean;
  needs_ownership_reconcile: boolean;
  messages: MobileChatMessageDto[];
  history_has_more: boolean;
  history_loading: boolean;
  is_orchestrator?: boolean;
  is_read_only?: boolean;
  supports_session_recovery?: boolean;
  runtime_capabilities_label?: string;
  active_recovery_session_id?: string;
  active_recovery_workflow_id?: string;
  active_recovery_step_id?: string;
}

export interface MobileSessionItemDto {
  provider: string;
  session_id: string;
  title: string;
  cwd: string;
  updated_at?: string;
  last_updated_at?: string;
  is_favorite?: boolean;
  assigned_slot?: string;
  bound_slot_id?: string;
  is_available?: boolean;
  status?: string;
}

export interface MobileDiscoveredSessionsDto {
  codex_sessions: MobileSessionItemDto[];
  agy_sessions: MobileSessionItemDto[];
  favorites: MobileSessionItemDto[];
}

export interface MobileLightAnalysisDto {
  key: string;
  target_kind: string;
  agent_label: string;
  status: string;
  analysis_vi: string;
  updated_at_label: string;
}

export interface MobileWorkflowTurnDto {
  turn_id: string;
  attempt_id?: string;
  operation_id: string;
  task_id: string;
  attempt_index: number;
  sequence_order: number;
  kind: string;
  action_label: string;
  slot_id: string;
  slot_name: string;
  time_label: string;
  started_time_label?: string;
  ended_time_label?: string;
  outcome_kind: string;
  outcome_label: string;
  outcome_tone: string;
  headline: string;
  summary_line: string;
  has_report: boolean;
  missing_report_note?: string;
  report_text: string;
  evidence_key?: string;
  translated_report_vi?: string;
  is_translating?: boolean;
  translation_error?: string;
  prompt_text?: string;
  prompt_truncated?: boolean;
  routing_badge?: string;
  can_retry?: boolean;
  report_truncated?: boolean;
  turn_analysis?: MobileLightAnalysisDto | null;
}

export interface MobileScopeExpansionDto {
  approval_id: string;
  status: string;
  status_label: string;
  status_tone: string;
  source?: string;
  source_label?: string;
  proposer_label?: string;
  summary?: string;
  reason?: string;
  evidence_excerpt?: string;
  current_paths: string[];
  proposed_add_paths: string[];
  after_paths: string[];
  saved_paths: string[];
  candidate_paths?: string[];
  can_approve_da3: boolean;
  can_run_repair_step: boolean;
  decision_note?: string;
}

export interface MobileStepAttachmentDto {
  attachment_id?: string;
  task_id: string;
  file_name: string;
  media_kind: string;
  mime_type: string;
  size_bytes: number;
  size_label: string;
  local_path?: string;
  download_url: string;
}

export interface MobileProposedTailStepDto {
  step_number: number;
  title: string;
  objective: string;
  target_paths: string[];
}

export interface MobileForwardReplanDto {
  anchor_task_id: string;
  from_step_number: number;
  old_total_steps: number;
  new_total_steps: number;
  locked_completed_steps: string[];
  reason_vi: string;
  proposed_tail_steps: MobileProposedTailStepDto[];
}

export interface MobileCommitSuggestionDto {
  task_id: string;
  scope_label: string;
  commit_message: string;
  designated_files: string[];
  already_staged_files: string[];
  deleted_files: string[];
  luna_available: boolean;
  committed_hash: string;
  commit_error: string;
  excluded_junk_count: number;
  suggested_ignore_rules: string[];
}

export interface MobilePermissionItemDto {
  item_id: string;
  kind: string;
  title: string;
  actor_label: string;
  reason_vi: string;
  selected_by_default: boolean;
}

export interface MobileOriginalStepDto {
  step_number: number;
  task_id: string;
  title: string;
  full_title?: string;
  objective: string;
  status_kind: string;
  status_label: string;
  status_tone: string;
  counts_as_passed: boolean;
  needs_attention: boolean;
  needs_reverify: boolean;
  needs_reassessment?: boolean;
  reassessment_budget_label?: string;
  prior_acceptance_note?: string;
  issue_headline?: string;
  issue_detail?: string;
  impact_summary?: string;
  action_needed?: string;
  latest_actor?: string;
  latest_time_label?: string;
  latest_turn_id?: string;
  target_paths: string[];
  activity_count: number;
  turns: MobileWorkflowTurnDto[];
  scope_expansion?: MobileScopeExpansionDto | null;
  blocker_case: string;
  codex_explanation_vi?: string;
  attachments: MobileStepAttachmentDto[];
  forward_replan?: MobileForwardReplanDto | null;
  commit_suggestion?: MobileCommitSuggestionDto | null;
  can_start_step?: boolean;
  pending_permission_items?: MobilePermissionItemDto[];
  rejected_permission_summary?: string;
  step_analysis?: MobileLightAnalysisDto | null;
  plan_adjustment_status?: string;
}

export interface MobileAcceptanceVideoOptionDto {
  video_id: string;
  label: string;
  path_hint: string;
}

export interface MobileWorkflowAcceptanceDto {
  visible: boolean;
  root_task_id: string;
  last_step_task_id: string;
  acceptance_mode: string;
  scenario_vi: string;
  selected_video_id: string;
  video_options: MobileAcceptanceVideoOptionDto[];
  status: string;
  active_slot_label: string;
  progress_line: string;
  report_markdown: string;
  verdict_summary_vi: string;
  evidence_files_count: number;
  tested_video_label: string;
  updated_at_label: string;
  user_accepted: boolean;
}

export interface MobileTaskSummaryDto {
  task_id: string;
  project_id: string;
  title: string;
  objective: string;
  state: string;
  state_label: string;
  state_tone: string;
  target_paths: string[];
  completed_steps: number;
  total_steps: number;
  created_at: string;
  updated_at: string;
  technical_accepted: boolean;
  user_accepted: boolean;
  blocker_reason: string;
  executor_slot: string;
  verifier_slot: string;
  created_at_label?: string;
  created_at_full_label?: string;
  display_title?: string;
}

export interface MobileWorkflowsDto {
  control_state: string;
  control_label: string;
  control_tone: string;
  execution_mode: string;
  execution_mode_label: string;
  is_paused: boolean;
  is_cancelling: boolean;
  action_busy: boolean;
  action_busy_label: string;
  can_run_primary: boolean;
  run_button_label: string;
  active_task_id: string;
  active_task_title: string;
  active_task_state_label: string;
  active_task_state_tone: string;
  completed_steps: number;
  total_steps: number;
  workflow_group_title?: string;
  created_at_label?: string;
  created_at_full_label?: string;
  passed_steps_count: number;
  attention_steps_count: number;
  reverify_steps_count: number;
  pending_steps_count: number;
  attention_step_number: number;
  attention_task_id: string;
  attention_callout: string;
  original_steps: MobileOriginalStepDto[];
  banner_kind: string;
  banner_text: string;
  codex_connected_for_mediation: boolean;
  can_accept_existing_targets: boolean;
  can_fast_accept_verified: boolean;
  tech_accepted: boolean;
  user_accepted: boolean;
  can_vcp_commit: boolean;
  vcp_commit_summary: string;
  tasks: MobileTaskSummaryDto[];
  v31_business_status_label?: string;
  v31_business_status_tone?: string;
  v31_code_preservation_label?: string;
  v31_plan_version?: number;
  v31_flowcard_answer?: {
    workflow_id: string;
    step_id: string;
    kind: string;
    verdict: string;
    text: string;
    created_at_ms: number;
  } | null;
  v31_luna_runtime_available?: boolean;
  workflow_acceptance?: MobileWorkflowAcceptanceDto | null;
}

export interface MobileGovernanceApprovalDto {
  approval_id: string;
  slot_id: string;
  slot_name: string;
  action_kind: string;
  scope: string;
  status: string;
  task_id: string;
  workspace_path: string;
  rationale: string;
  created_at: string;
}

export interface MobileOwnershipDto {
  ownership_id: string;
  holder_slot: string;
  task_id: string;
  mode: string;
  state: string;
  path_scope: string[];
}

export interface MobileGovernanceDto {
  rules: Array<{ rule_id: string; tier: string; effect: string; summary: string }>;
  approvals: MobileGovernanceApprovalDto[];
  ownerships: MobileOwnershipDto[];
}

export interface MobileBudgetDto {
  key: string;
  label: string;
  used: number;
  limit: number;
  default_limit: number;
  can_reset_used: boolean;
}

export interface MobileArtifactDto {
  artifact_id: string;
  project_id: string;
  task_id: string;
  operation_id: string;
  category: string;
  artifact_type: string;
  title: string;
  producer_slot: string;
  validity_status: string;
  location_ref: string;
  summary_md: string;
  translation_key?: string;
  translated_vi?: string;
  is_translating?: boolean;
  translation_error?: string;
  updated_at: string;
}

export interface MobileSettingsDto {
  language: string;
  notifications_enabled: boolean;
  sound_notifications_enabled: boolean;
  toast_duration_secs: number;
  translator_idle_timeout_secs: number;
  evidence_handover_max_bytes: number;
  reassessment_failure_threshold: number;
  max_retained_journal_rows: number;
  vcp_local_commit_enabled: boolean;
  bridge_docs_enabled: boolean;
  bridge_docs_folder: string;
  bridge_docs_auto_gitignore: boolean;
  gitignore_status_label: string;
  gitignore_status_tone: string;
  exported_plans_count: number;
  warning_text: string;
  state_db_path: string;
  tailscale_ip: string;
  mobile_sync_port: number;
  mobile_paired_count: number;
  mobile_ntfy_enabled: boolean;
  mobile_ntfy_server: string;
  mobile_ntfy_topic: string;
  codex_cli_status: string;
  codex_cli_version: string;
  agy_cli_status: string;
  agy_cli_version: string;
  coordinator_agent?: string;
  codex_quota_exhausted?: boolean;
}

export interface MobileSyncStateDto {
  server_boot_id: string;
  seq_id: number;
  server_time_ms: number;
  pc_name: string;
  language: string;
  active_project_id: string;
  active_project_name: string;
  active_workspace_path: string;
  projects: MobileProjectDto[];
  quotas: MobileQuotasDto;
  group_messages: MobileChatMessageDto[];
  slots: MobileSlotDto[];
  discovered_sessions: MobileDiscoveredSessionsDto;
  workflows: MobileWorkflowsDto;
  governance: MobileGovernanceDto;
  budgets: MobileBudgetDto[];
  artifacts: MobileArtifactDto[];
  settings: MobileSettingsDto;
  domain_revisions: Record<string, number>;
  v31_mode_suggestion: string;
  v31_survey_target: string;
  group_history_has_more?: boolean;
  // V4.0 additive fields
  v4_capabilities?: V4HostCapabilitiesDto;
  v4_agent_messages?: V4AgentMessageDto[];
  v4_delegations?: V4DelegationDto[];
}

export interface V4HostCapabilitiesDto {
  probed_at?: string;
  codex_available?: boolean;
  codex_version?: string;
  codex_sol_available?: boolean;
  codex_luna_available?: boolean;
  codex_image_input?: boolean;
  agy_available?: boolean;
  agy_version?: string;
  agy_helium_available?: boolean;
  agy_neon_available?: boolean;
  agy_hydragon_available?: boolean;
  agy_carbon_available?: boolean;
  agy_image_input?: boolean;
  desktop_gui_interactive?: boolean;
  notes?: string[];
}

export interface V4AgentMessageDto {
  message_id: string;
  task_id?: string;
  step_id?: string;
  sender: string;
  recipient: string;
  kind: string;
  summary: string;
  body?: string;
  context_revision?: number;
  delivery_state?: string;
  sent_at?: string;
}

export interface V4DelegationDto {
  delegation_id: string;
  task_id: string;
  goal_summary?: string;
  status: string;
  revision: number;
  updated_at?: string;
}

export const EMPTY_STATE: MobileSyncStateDto = {
  server_boot_id: '',
  seq_id: 0,
  server_time_ms: 0,
  pc_name: 'Chưa kết nối PC',
  language: 'vi',
  active_project_id: '',
  active_project_name: 'Chưa chọn dự án',
  active_workspace_path: '',
  projects: [],
  quotas: {
    codex_5h_pct: -1,
    codex_wk_pct: -1,
    codex_summary: 'Chưa tải hạn mức',
    agy_5h_pct: -1,
    agy_wk_pct: -1,
    agy_summary: 'Chưa tải hạn mức',
    refreshing: false,
  },
  group_messages: [],
  slots: [],
  discovered_sessions: { codex_sessions: [], agy_sessions: [], favorites: [] },
  workflows: {
    control_state: 'idle',
    control_label: 'SẴN SÀNG',
    control_tone: 'green',
    execution_mode: 'manual',
    execution_mode_label: 'Chạy Từng Bước',
    is_paused: false,
    is_cancelling: false,
    action_busy: false,
    action_busy_label: '',
    can_run_primary: false,
    run_button_label: 'Chạy Bước',
    active_task_id: '',
    active_task_title: 'Chưa có quy trình đang chọn',
    active_task_state_label: 'Sẵn sàng',
    active_task_state_tone: 'gray',
    completed_steps: 0,
    total_steps: 0,
    passed_steps_count: 0,
    attention_steps_count: 0,
    reverify_steps_count: 0,
    pending_steps_count: 0,
    attention_step_number: 0,
    attention_task_id: '',
    attention_callout: '',
    original_steps: [],
    banner_kind: '',
    banner_text: '',
    codex_connected_for_mediation: false,
    can_accept_existing_targets: false,
    can_fast_accept_verified: false,
    tech_accepted: false,
    user_accepted: false,
    can_vcp_commit: false,
    vcp_commit_summary: '',
    tasks: [],
  },
  governance: { rules: [], approvals: [], ownerships: [] },
  budgets: [],
  artifacts: [],
  settings: {
    language: 'vi',
    notifications_enabled: true,
    sound_notifications_enabled: true,
    toast_duration_secs: 6,
    translator_idle_timeout_secs: 180,
    evidence_handover_max_bytes: 3600,
    reassessment_failure_threshold: 2,
    max_retained_journal_rows: 2000,
    vcp_local_commit_enabled: false,
    bridge_docs_enabled: true,
    bridge_docs_folder: '.bridge',
    bridge_docs_auto_gitignore: true,
    gitignore_status_label: '',
    gitignore_status_tone: 'gray',
    exported_plans_count: 0,
    warning_text: '',
    state_db_path: '',
    tailscale_ip: '',
    mobile_sync_port: 47821,
    mobile_paired_count: 0,
    mobile_ntfy_enabled: false,
    mobile_ntfy_server: 'https://ntfy.sh',
    mobile_ntfy_topic: '',
    codex_cli_status: 'Chưa kết nối',
    codex_cli_version: '',
    agy_cli_status: 'Chưa kết nối',
    agy_cli_version: '',
  },
  domain_revisions: {},
  v31_mode_suggestion: '',
  v31_survey_target: 'auto',
  group_history_has_more: false,
};

export function normalizeState(raw: Partial<MobileSyncStateDto> | null | undefined): MobileSyncStateDto {
  if (!raw || typeof raw !== 'object') return EMPTY_STATE;
  const wf = raw.workflows ? { ...EMPTY_STATE.workflows, ...raw.workflows } : EMPTY_STATE.workflows;
  const origSteps = Array.isArray(wf.original_steps)
    ? wf.original_steps.map((s) => ({
        ...s,
        target_paths: Array.isArray(s.target_paths) ? s.target_paths : [],
        turns: Array.isArray(s.turns) ? s.turns : [],
        attachments: Array.isArray(s.attachments) ? s.attachments : [],
        pending_permission_items: Array.isArray(s.pending_permission_items) ? s.pending_permission_items : [],
      }))
    : [];
  return {
    ...EMPTY_STATE,
    ...raw,
    projects: Array.isArray(raw.projects) ? raw.projects : [],
    quotas: raw.quotas ? { ...EMPTY_STATE.quotas, ...raw.quotas } : EMPTY_STATE.quotas,
    group_messages: Array.isArray(raw.group_messages) ? raw.group_messages : [],
    slots: Array.isArray(raw.slots)
      ? raw.slots.map((s) => ({
          ...s,
          messages: Array.isArray(s.messages) ? s.messages : [],
        }))
      : [],
    discovered_sessions: raw.discovered_sessions
      ? {
          codex_sessions: Array.isArray(raw.discovered_sessions.codex_sessions) ? raw.discovered_sessions.codex_sessions : [],
          agy_sessions: Array.isArray(raw.discovered_sessions.agy_sessions) ? raw.discovered_sessions.agy_sessions : [],
          favorites: Array.isArray(raw.discovered_sessions.favorites) ? raw.discovered_sessions.favorites : [],
        }
      : EMPTY_STATE.discovered_sessions,
    workflows: {
      ...wf,
      tasks: Array.isArray(wf.tasks) ? wf.tasks : [],
      original_steps: origSteps,
    },
    governance: raw.governance
      ? {
          rules: Array.isArray(raw.governance.rules) ? raw.governance.rules : [],
          approvals: Array.isArray(raw.governance.approvals) ? raw.governance.approvals : [],
          ownerships: Array.isArray(raw.governance.ownerships) ? raw.governance.ownerships : [],
        }
      : EMPTY_STATE.governance,
    budgets: Array.isArray(raw.budgets) ? raw.budgets : [],
    artifacts: Array.isArray(raw.artifacts) ? raw.artifacts : [],
    settings: raw.settings ? { ...EMPTY_STATE.settings, ...raw.settings } : EMPTY_STATE.settings,
    domain_revisions: raw.domain_revisions && typeof raw.domain_revisions === 'object'
      ? { ...raw.domain_revisions }
      : {},
    v31_mode_suggestion: typeof raw.v31_mode_suggestion === 'string' ? raw.v31_mode_suggestion : '',
    v31_survey_target: typeof raw.v31_survey_target === 'string' ? raw.v31_survey_target : 'auto',
    group_history_has_more: Boolean(raw.group_history_has_more),
    v4_capabilities: raw.v4_capabilities && typeof raw.v4_capabilities === 'object' ? raw.v4_capabilities : undefined,
    v4_agent_messages: Array.isArray(raw.v4_agent_messages) ? raw.v4_agent_messages : [],
    v4_delegations: Array.isArray(raw.v4_delegations) ? raw.v4_delegations : [],
  };
}
