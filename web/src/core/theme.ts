import type { ConnectionBadgeState } from './types';

export interface TonePalette {
  fg: string;
  bg: string;
  border: string;
}

export function toneColors(tone: string | undefined): TonePalette {
  switch ((tone ?? '').toLowerCase()) {
    case 'green':
    case 'emerald':
    case 'completed':
    case 'connected':
      return { fg: '#16A34A', bg: '#F0FDF4', border: '#BBF7D0' };
    case 'blue':
    case 'running':
    case 'active':
      return { fg: '#2563EB', bg: '#EFF6FF', border: '#BFDBFE' };
    case 'amber':
    case 'warning':
    case 'paused':
    case 'blocked':
      return { fg: '#D97706', bg: '#FEF3C7', border: '#FDE68A' };
    case 'red':
    case 'danger':
    case 'failed':
    case 'error':
      return { fg: '#DC2626', bg: '#FEF2F2', border: '#FECACA' };
    default:
      return { fg: '#475569', bg: '#F1F5F9', border: '#E2E8F0' };
  }
}

export function workStatusPalette(state: string, userAccepted = false): TonePalette {
  if (userAccepted) return toneColors('green');
  const s = (state ?? '').trim().toLowerCase();
  if (s === 'user_accepted' || s === 'accepted_user' || s === 'verified_pass') return toneColors('green');
  if (s === 'failed' || s === 'error' || s === 'rejected') return toneColors('red');
  if (['paused', 'blocked', 'needs_action', 'awaiting_user', 'awaiting_scope', 'needs_recheck'].includes(s)) {
    return toneColors('amber');
  }
  if (['running', 'in_progress', 'active', 'ready'].includes(s)) return toneColors('blue');
  return toneColors('gray');
}

export function connectionPalette(badge: ConnectionBadgeState): TonePalette & { label: string; dot: string } {
  switch (badge.kind) {
    case 'connected':
      return {
        ...toneColors('green'),
        label: badge.latencyMs > 0 ? `Đã kết nối · ${badge.latencyMs}ms` : 'Đã kết nối',
        dot: '#16A34A',
      };
    case 'connecting':
      return { ...toneColors('amber'), label: 'Đang kết nối...', dot: '#D97706' };
    case 'reconnecting':
      return { ...toneColors('red'), label: 'Đang nối lại...', dot: '#DC2626' };
    case 'unpaired':
      return { ...toneColors('gray'), label: 'Chưa ghép nối', dot: '#64748B' };
  }
}

export interface SlotIdentity {
  slotId: string;
  slotNumber: string;
  shortName: string;
  roleLabel: string;
  isWorkflowOnly: boolean;
  fg: string;
  bg: string;
  border: string;
}

export function slotIdentity(slotId: string, displayName?: string, roleLabel?: string): SlotIdentity {
  const key = (slotId ?? '').trim().toLowerCase();
  switch (key) {
    case 'codex':
      return {
        slotId: 'codex',
        slotNumber: '01',
        shortName: displayName || 'Codex',
        roleLabel: roleLabel || 'Điều phối & Lập kế hoạch',
        isWorkflowOnly: false,
        fg: '#2563EB',
        bg: '#EFF6FF',
        border: '#BFDBFE',
      };
    case 'hydrogen':
      return {
        slotId: 'hydrogen',
        slotNumber: '02',
        shortName: displayName || 'Hydrogen',
        roleLabel: roleLabel || 'Khảo sát & Tổng hợp',
        isWorkflowOnly: false,
        fg: '#0891B2',
        bg: '#ECFEFF',
        border: '#A5F3FC',
      };
    case 'neon':
      return {
        slotId: 'neon',
        slotNumber: '03',
        shortName: displayName || 'Neon',
        roleLabel: roleLabel || 'Thực thi & Sửa lỗi',
        isWorkflowOnly: false,
        fg: '#D97706',
        bg: '#FEF3C7',
        border: '#FDE68A',
      };
    case 'carbon':
      return {
        slotId: 'carbon',
        slotNumber: '04',
        shortName: displayName || 'Carbon',
        roleLabel: roleLabel || 'Kiểm chứng độc lập',
        isWorkflowOnly: false,
        fg: '#16A34A',
        bg: '#F0FDF4',
        border: '#BBF7D0',
      };
    case 'agent6':
    case 'agent_6':
    case 'agent-6':
    case 'helium':
      return {
        slotId: 'agent6',
        slotNumber: '06',
        shortName: displayName || 'Helium',
        roleLabel: roleLabel || 'Khảo sát & Phụ trợ (Gemini Helium)',
        isWorkflowOnly: true,
        fg: '#475569',
        bg: '#F1F5F9',
        border: '#CBD5E1',
      };
    case 'neon_orchestrator':
    case 'neon-orchestrator':
    case 'neon_orch':
      return {
        slotId: 'neon_orchestrator',
        slotNumber: '07',
        shortName: displayName || 'Neon Orchestrator',
        roleLabel: roleLabel || 'Phục hồi môi trường, build & sửa lỗi',
        isWorkflowOnly: true,
        fg: '#0F766E',
        bg: '#CCFBF1',
        border: '#99F6E4',
      };
    case 'carbon_orchestrator':
    case 'carbon-orchestrator':
    case 'carbon_orch':
      return {
        slotId: 'carbon_orchestrator',
        slotNumber: '08',
        shortName: displayName || 'Carbon Orchestrator',
        roleLabel: roleLabel || 'Kiểm chứng thực tế GUI/WAV & bằng chứng',
        isWorkflowOnly: true,
        fg: '#0F766E',
        bg: '#CCFBF1',
        border: '#99F6E4',
      };
    default:
      return {
        slotId: key || 'flexible',
        slotNumber: '05',
        shortName: displayName || 'Agent Con',
        roleLabel: roleLabel || 'Nhiệm vụ linh hoạt',
        isWorkflowOnly: false,
        fg: '#7C3AED',
        bg: '#F5F3FF',
        border: '#DDD6FE',
      };
  }
}

export function artifactValidityPalette(validityStatus: string): TonePalette & { label: string } {
  const v = (validityStatus ?? '').toLowerCase();
  if (v.includes('hết hạn') || v.includes('expired') || v.includes('invalid') || v.includes('lỗi') || v.includes('stale')) {
    return { ...toneColors('red'), label: validityStatus || 'Hết hiệu lực' };
  }
  if (v.includes('cập nhật') || v.includes('update') || v.includes('pending') || v.includes('chờ') || v.includes('draft') || v.includes('tạm')) {
    return { ...toneColors('amber'), label: validityStatus || 'Chờ cập nhật' };
  }
  if (v.includes('hợp lệ') || v.includes('valid') || v.includes('active') || v.includes('pass')) {
    return { ...toneColors('green'), label: validityStatus };
  }
  return { ...toneColors('gray'), label: validityStatus || 'Chưa xác định' };
}

export function notifIconKind(title: string, tone: string):
  | 'error'
  | 'block'
  | 'permission'
  | 'disconnected'
  | 'plan'
  | 'acceptance'
  | 'reply'
  | 'warning'
  | 'done' {
  const low = (title ?? '').toLowerCase();
  if (tone === 'red' || low.includes('lỗi dừng') || low.includes('failed')) return 'error';
  if (low.includes('· block') || low.includes('bị chặn')) return 'block';
  if (low.includes('duyệt quyền') || low.includes('duyệt phạm vi') || low.includes('quyền ghi') || low.includes('phạm vi') || low.includes('approval')) return 'permission';
  if (low.includes('chưa kết nối') || low.includes('mất kết nối') || low.includes('disconnected')) return 'disconnected';
  if (low.includes('kế hoạch') || low.includes('plan')) return 'plan';
  if (low.includes('nghiệm thu') || low.includes('accept')) return 'acceptance';
  if (low.includes('đã trả lời') || low.includes('khảo sát xong') || low.includes('replied')) return 'reply';
  if (tone === 'amber') return 'warning';
  return 'done';
}

export function formatShortTime(ms: number): string {
  if (!ms) return '';
  const d = new Date(ms);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pad(d.getHours())}:${pad(d.getMinutes())} ${pad(d.getDate())}/${pad(d.getMonth() + 1)}`;
}
