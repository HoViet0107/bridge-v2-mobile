import React from 'react';
import {
  AlertTriangle,
  Ban,
  Bell,
  BellRing,
  CheckCircle2,
  ClipboardCheck,
  Cpu,
  FileText,
  Layers,
  Loader2,
  Lock,
  MessageSquare,
  PlugZap,
  Search,
  ShieldAlert,
  ShieldCheck,
  Siren,
  Sparkles,
  Wrench,
  X,
  Zap,
} from 'lucide-react';
import { notifIconKind, slotIdentity, toneColors } from '../core/theme';

export const BridgeCard: React.FC<{
  children: React.ReactNode;
  className?: string;
  bg?: string;
  border?: string;
}> = ({ children, className = '', bg = '#FFFFFF', border = '#E2E8F0' }) => (
  <div
    className={`shrink-0 w-full max-w-full min-w-0 rounded-[14px] p-3.5 flex flex-col gap-2.5 ${className}`}
    style={{ backgroundColor: bg, border: `1px solid ${border}` }}
  >
    {children}
  </div>
);

export const StatusPill: React.FC<{
  text: string;
  tone?: string;
  showDot?: boolean;
  className?: string;
}> = ({ text, tone = 'gray', showDot = true, className = '' }) => {
  const c = toneColors(tone);
  return (
    <span
      className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-[11px] font-semibold whitespace-nowrap ${className}`}
      style={{ color: c.fg, backgroundColor: c.bg, border: `1px solid ${c.border}` }}
    >
      {showDot && <span className="w-1.5 h-1.5 rounded-full shrink-0" style={{ backgroundColor: c.fg }} />}
      {text}
    </span>
  );
};

export const BusyButton: React.FC<{
  title: string;
  busyTitle?: string;
  icon?: React.ReactNode;
  variant?: 'primary' | 'emerald' | 'amber' | 'danger' | 'outline' | 'teal';
  isBusy?: boolean;
  disabled?: boolean;
  fullWidth?: boolean;
  className?: string;
  onClick?: () => void;
  type?: 'button' | 'submit';
}> = ({
  title,
  busyTitle,
  icon,
  variant = 'primary',
  isBusy = false,
  disabled = false,
  fullWidth = false,
  className = '',
  onClick,
  type = 'button',
}) => {
  const styleMap: Record<string, string> = {
    primary: 'bg-[#2563EB] text-white border-[#2563EB] active:bg-[#1D4ED8]',
    emerald: 'bg-[#16A34A] text-white border-[#16A34A] active:bg-[#15803D]',
    amber: 'bg-[#D97706] text-white border-[#D97706] active:bg-[#B45309]',
    danger: 'bg-[#DC2626] text-white border-[#DC2626] active:bg-[#B91C1C]',
    teal: 'bg-[#0F766E] text-white border-[#0F766E] active:bg-[#115E59]',
    outline: 'bg-white text-[#0F172A] border-[#CBD5E1] active:bg-[#F1F5F9]',
  };
  const off = disabled || isBusy;
  return (
    <button
      type={type}
      disabled={off}
      onClick={onClick}
      className={`inline-flex items-center justify-center gap-1.5 px-3.5 py-2.5 min-h-[42px] rounded-xl text-[13px] font-bold border transition-opacity ${
        styleMap[variant]
      } ${fullWidth ? 'w-full' : ''} ${off ? 'opacity-55 cursor-not-allowed' : 'cursor-pointer'} ${className}`}
    >
      {isBusy ? <Loader2 className="w-4 h-4 animate-spin shrink-0" /> : icon}
      <span className="truncate">{isBusy ? busyTitle || 'Đang xử lý...' : title}</span>
    </button>
  );
};

export const EmptyStateCard: React.FC<{
  icon: React.ReactNode;
  title: string;
  message: string;
  actionLabel?: string;
  onAction?: () => void;
}> = ({ icon, title, message, actionLabel, onAction }) => (
  <BridgeCard className="items-center text-center py-7">
    <div className="text-[#64748B]">{icon}</div>
    <div className="text-[15px] font-bold text-[#0F172A]">{title}</div>
    <div className="text-[13px] text-[#475569] leading-snug max-w-[320px]">{message}</div>
    {actionLabel && onAction && (
      <button
        type="button"
        onClick={onAction}
        className="mt-1 px-4 py-2 min-h-[40px] rounded-full text-[13px] font-semibold bg-[#EFF6FF] text-[#2563EB] border border-[#BFDBFE]"
      >
        {actionLabel}
      </button>
    )}
  </BridgeCard>
);

export const NotifGlyph: React.FC<{ title: string; tone: string; size?: number }> = ({
  title,
  tone,
  size = 18,
}) => {
  const kind = notifIconKind(title, tone);
  const props = { size, strokeWidth: 2.2 };
  switch (kind) {
    case 'error':
      return <Siren {...props} className="text-[#DC2626]" />;
    case 'block':
      return <Ban {...props} className="text-[#D97706]" />;
    case 'permission':
      return <Lock {...props} className="text-[#D97706]" />;
    case 'disconnected':
      return <PlugZap {...props} className="text-[#DC2626]" />;
    case 'plan':
      return <FileText {...props} className="text-[#2563EB]" />;
    case 'acceptance':
      return <ClipboardCheck {...props} className="text-[#2563EB]" />;
    case 'reply':
      return <MessageSquare {...props} className="text-[#2563EB]" />;
    case 'warning':
      return <AlertTriangle {...props} className="text-[#D97706]" />;
    default:
      return <CheckCircle2 {...props} className="text-[#16A34A]" />;
  }
};

export const BellIconButton: React.FC<{
  unreadCount: number;
  hasCritical: boolean;
  hasPending: boolean;
  onClick: () => void;
}> = ({ unreadCount, hasCritical, hasPending, onClick }) => (
  <button
    type="button"
    onClick={onClick}
    aria-label={unreadCount > 0 ? `Thông báo, ${unreadCount} chưa đọc` : 'Thông báo'}
    className="relative w-11 h-11 flex items-center justify-center rounded-full active:bg-[#F1F5F9] shrink-0"
  >
    {hasCritical ? (
      <BellRing className="w-5 h-5 text-[#DC2626]" />
    ) : unreadCount > 0 || hasPending ? (
      <Bell className="w-5 h-5 text-[#2563EB]" />
    ) : (
      <Bell className="w-5 h-5 text-[#475569]" />
    )}
    {unreadCount > 0 && (
      <span
        className={`absolute top-1.5 right-1 min-w-[18px] h-[18px] px-1 rounded-full text-[10px] font-bold text-white flex items-center justify-center border-2 border-white ${
          hasCritical ? 'bg-[#DC2626]' : 'bg-[#D97706]'
        }`}
      >
        {unreadCount > 99 ? '99+' : unreadCount}
      </span>
    )}
  </button>
);

export const BottomSheet: React.FC<{
  open: boolean;
  title: string;
  subtitle?: string;
  footer?: React.ReactNode;
  onClose: () => void;
  children: React.ReactNode;
}> = ({ open, title, subtitle, footer, onClose, children }) => {
  if (!open) return null;
  return (
    <div className="fixed inset-0 z-50 flex flex-col justify-end bg-black/35 backdrop-blur-[1.5px]" onClick={onClose}>
      <div
        className={`animate-sheet-up w-full max-w-[600px] mx-auto bg-[#F8FAFC] rounded-t-[22px] max-h-[92dvh] flex flex-col shadow-2xl border-t border-[#E2E8F0] ${
          footer ? '' : 'safe-pb'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="bg-white rounded-t-[22px] border-b border-[#E2E8F0] shrink-0">
          <div className="pt-2 pb-0.5 flex justify-center">
            <div className="w-9 h-1 rounded-full bg-[#CBD5E1]" />
          </div>
          <div className="flex items-center justify-between px-4 py-2.5">
            <div className="min-w-0 pr-2">
              <div className="text-[15.5px] font-bold text-[#0F172A] truncate">{title}</div>
              {subtitle && <div className="text-[11.5px] text-[#64748B] truncate mt-0.5">{subtitle}</div>}
            </div>
            <button
              type="button"
              onClick={onClose}
              aria-label="Đóng"
              className="tap-scale w-8 h-8 rounded-full bg-[#E2E8F0]/80 flex items-center justify-center text-[#475569] shrink-0"
            >
              <X className="w-4 h-4" />
            </button>
          </div>
        </div>
        <div className="overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3 flex-1 bg-[#F8FAFC] min-w-0">{children}</div>
        {footer && (
          <div className="px-4 pt-2.5 pb-3 bg-white border-t border-[#E2E8F0] safe-pb shrink-0">
            {footer}
          </div>
        )}
      </div>
    </div>
  );
};

export const SlotIcon: React.FC<{
  slotId: string;
  size?: 'xs' | 'sm' | 'md' | 'lg';
  className?: string;
}> = ({ slotId, size = 'md', className = '' }) => {
  const key = (slotId ?? '').trim().toLowerCase();
  const id = slotIdentity(key);
  const dimMap = {
    xs: { box: 'w-5 h-5 rounded-md', icon: 'w-3 h-3' },
    sm: { box: 'w-7 h-7 rounded-lg', icon: 'w-3.5 h-3.5' },
    md: { box: 'w-10 h-10 rounded-full', icon: 'w-[18px] h-[18px]' },
    lg: { box: 'w-12 h-12 rounded-2xl', icon: 'w-6 h-6' },
  };
  const dim = dimMap[size];
  const iconCls = `${dim.icon} shrink-0`;
  const renderIcon = () => {
    switch (key) {
      case 'codex':
      case 'group':
        return <Sparkles className={iconCls} strokeWidth={2.2} />;
      case 'hydrogen':
        return <Search className={iconCls} strokeWidth={2.2} />;
      case 'neon':
        return <Zap className={iconCls} strokeWidth={2.2} />;
      case 'carbon':
        return <ShieldCheck className={iconCls} strokeWidth={2.2} />;
      case 'neon_orchestrator':
        return <Wrench className={iconCls} strokeWidth={2.2} />;
      case 'carbon_orchestrator':
        return <ShieldAlert className={iconCls} strokeWidth={2.2} />;
      case 'agent6':
      case 'subagent':
        return <Layers className={iconCls} strokeWidth={2.2} />;
      default:
        return <Cpu className={iconCls} strokeWidth={2.2} />;
    }
  };
  return (
    <span
      className={`inline-flex items-center justify-center shrink-0 ${dim.box} ${className}`}
      style={{ color: id.fg, backgroundColor: id.bg, border: `1px solid ${id.border}` }}
    >
      {renderIcon()}
    </span>
  );
};

export const SlotIdentityChip: React.FC<{
  slotId: string;
  label?: string;
  compact?: boolean;
  className?: string;
}> = ({ slotId, label, compact = false, className = '' }) => {
  const id = slotIdentity(slotId);
  return (
    <span
      className={`inline-flex items-center gap-1 rounded-full font-semibold whitespace-nowrap ${
        compact ? 'px-2 py-0.5 text-[10.5px]' : 'px-2.5 py-0.5 text-[11px]'
      } ${className}`}
      style={{ color: id.fg, backgroundColor: id.bg, border: `1px solid ${id.border}` }}
    >
      <span className="w-1.5 h-1.5 rounded-full shrink-0" style={{ backgroundColor: id.fg }} />
      {label || id.shortName}
    </span>
  );
};

export const SearchInputBar: React.FC<{
  value: string;
  onChange: (value: string) => void;
  placeholder?: string;
  className?: string;
}> = ({ value, onChange, placeholder = 'Tìm kiếm...', className = '' }) => (
  <div className={`relative flex items-center bg-white border border-[#E2E8F0] rounded-xl px-3 h-10 shrink-0 ${className}`}>
    <Search className="w-4 h-4 text-[#64748B] shrink-0 mr-2" />
    <input
      type="text"
      value={value}
      onChange={(e) => onChange(e.target.value)}
      placeholder={placeholder}
      className="flex-1 min-w-0 text-[13px] text-[#0F172A] placeholder:text-[#94A3B8] bg-transparent outline-none"
    />
    {value && (
      <button
        type="button"
        onClick={() => onChange('')}
        aria-label="Xóa tìm kiếm"
        className="w-5 h-5 rounded-full bg-[#E2E8F0] text-[#475569] flex items-center justify-center shrink-0 ml-1"
      >
        <X className="w-3 h-3" />
      </button>
    )}
  </div>
);
