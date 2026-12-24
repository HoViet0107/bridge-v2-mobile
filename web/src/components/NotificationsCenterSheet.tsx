import React, { useMemo, useState } from 'react';
import { CheckCheck, CheckCircle2, ChevronRight, Settings } from 'lucide-react';
import type { BridgeNotificationItem } from '../core/notificationStore';
import { useBridgeStore } from '../core/syncStore';
import { formatShortTime } from '../core/theme';
import { BottomSheet, BridgeCard, BusyButton, EmptyStateCard, NotifGlyph, SearchInputBar, StatusPill } from './UiAtoms';

export const NotificationsCenterSheet: React.FC = () => {
  const store = useBridgeStore();
  const [filter, setFilter] = useState<'all' | 'pending' | 'unread'>('all');
  const [search, setSearch] = useState('');
  const [detail, setDetail] = useState<BridgeNotificationItem | null>(null);

  const list = useMemo(() => {
    const q = search.trim().toLowerCase();
    return store.notifications.filter((n) => {
      if (filter === 'pending' && n.resolution !== 'pendingAction') return false;
      if (filter === 'unread' && n.isRead) return false;
      if (!q) return true;
      return (
        n.title.toLowerCase().includes(q) ||
        n.body.toLowerCase().includes(q) ||
        (n.targetTaskId || '').toLowerCase().includes(q)
      );
    });
  }, [store.notifications, filter, search]);

  const jumpToItem = (item: BridgeNotificationItem) => {
    store.markNotifRead(item.id);
    setDetail(null);
    store.setShowNotifSheet(false);
    if (item.targetPlanUid) {
      store.navigateToPlanCard(item.targetPlanUid);
    } else if (item.targetTaskId) {
      store.navigateToWorkflowStep(item.targetTaskId);
    } else if (item.targetPage >= 0 && item.targetPage <= 4) {
      store.setSelectedTab(item.targetPage);
    }
  };

  return (
    <BottomSheet
      open={store.showNotifSheet}
      title="Trung tâm thông báo"
      subtitle={`${store.pendingActionCount} cần xử lý · ${store.unreadCount} chưa đọc`}
      onClose={() => {
        setDetail(null);
        store.setShowNotifSheet(false);
      }}
    >
      {detail ? (
        <div className="flex flex-col gap-3">
          <button
            type="button"
            onClick={() => setDetail(null)}
            className="text-[13px] font-semibold text-[#2563EB] self-start"
          >
            ‹ Quay lại danh sách
          </button>
          <BridgeCard>
            <div className="flex items-start gap-2.5">
              <div className="w-9 h-9 rounded-full bg-[#F1F5F9] flex items-center justify-center shrink-0">
                <NotifGlyph title={detail.title} tone={detail.tone} size={20} />
              </div>
              <div className="min-w-0 flex-1">
                <div className="text-[15px] font-bold text-[#0F172A] leading-snug">{detail.title}</div>
                <div className="text-[11.5px] text-[#64748B] mt-0.5">{formatShortTime(detail.createdAtMs)}</div>
              </div>
            </div>
            <div className="text-[13.5px] text-[#334155] whitespace-pre-wrap break-words [overflow-wrap:anywhere] leading-relaxed bg-[#F8FAFC] p-3 rounded-xl border border-[#E2E8F0]">
              {detail.body || 'Không có mô tả chi tiết bổ sung.'}
            </div>
            <div className="flex flex-wrap gap-1.5">
              <StatusPill text={detail.level} tone={detail.level === 'N4' ? 'red' : detail.level === 'N3' ? 'amber' : 'blue'} showDot={false} />
              <StatusPill
                text={
                  detail.resolution === 'resolvedOnPC'
                    ? '✓ Đã xử lý từ PC'
                    : detail.resolution === 'resolvedLocal'
                    ? 'Đã xử lý'
                    : detail.resolution === 'pendingAction'
                    ? 'Cần xử lý'
                    : 'Thông tin'
                }
                tone={
                  detail.resolution === 'pendingAction'
                    ? 'amber'
                    : detail.resolution === 'resolvedOnPC' || detail.resolution === 'resolvedLocal'
                    ? 'green'
                    : 'gray'
                }
              />
            </div>
            {detail.resolvedNote && (
              <div className="text-[12px] text-[#16A34A] font-medium">{detail.resolvedNote}</div>
            )}
            {(detail.targetPlanUid || detail.targetTaskId || detail.targetPage >= 0) && (
              <BusyButton title="Mở để xử lý ngay" variant="primary" fullWidth onClick={() => jumpToItem(detail)} />
            )}
            {detail.resolution === 'pendingAction' && (
              <BusyButton
                title="Đánh dấu đã xử lý trên máy này"
                variant="outline"
                fullWidth
                onClick={() => {
                  store.markNotifResolvedLocal(detail.id);
                  setDetail(null);
                }}
              />
            )}
          </BridgeCard>
        </div>
      ) : (
        <>
          <SearchInputBar
            value={search}
            onChange={setSearch}
            placeholder="Tìm thông báo, mã TASK hoặc nội dung..."
          />

          <div className="flex items-center gap-2">
            <div className="flex gap-1.5 flex-1 overflow-x-auto no-scrollbar">
              {[
                { id: 'all', label: `Tất cả (${store.notifications.length})` },
                { id: 'pending', label: `Cần xử lý (${store.pendingActionCount})` },
                { id: 'unread', label: `Chưa đọc (${store.unreadCount})` },
              ].map((t) => (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => setFilter(t.id as 'all' | 'pending' | 'unread')}
                  className={`px-3 py-1.5 rounded-full text-[12px] font-semibold whitespace-nowrap border ${
                    filter === t.id
                      ? 'bg-[#2563EB] text-white border-[#2563EB]'
                      : 'bg-white text-[#475569] border-[#E2E8F0]'
                  }`}
                >
                  {t.label}
                </button>
              ))}
            </div>
            <button
              type="button"
              aria-label="Cài đặt thông báo"
              onClick={() => store.openSettingsPage('notifications')}
              className="w-8 h-8 rounded-full bg-white border border-[#E2E8F0] flex items-center justify-center text-[#475569] shrink-0"
            >
              <Settings className="w-4 h-4" />
            </button>
            {store.unreadCount > 0 && (
              <button
                type="button"
                onClick={() => store.markAllNotifRead()}
                className="inline-flex items-center gap-1 text-[11.5px] font-bold text-[#2563EB] whitespace-nowrap shrink-0"
              >
                <CheckCheck className="w-3.5 h-3.5" />
                Đọc hết
              </button>
            )}
          </div>

          {list.length === 0 ? (
            <EmptyStateCard
              icon={<CheckCircle2 className="w-8 h-8" />}
              title="Không có thông báo"
              message="Chỉ các mục cần bạn phê duyệt, bị chặn, lỗi dừng hoặc nghiệm thu mới bật cảnh báo nổi."
            />
          ) : (
            <div className="flex flex-col gap-2">
              {list.map((item) => (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => {
                    store.markNotifRead(item.id);
                    setDetail(item);
                  }}
                  className={`shrink-0 w-full text-left rounded-[14px] p-3 border flex items-start gap-2.5 transition-colors ${
                    item.isRead ? 'bg-white border-[#E2E8F0]' : 'bg-[#EFF6FF]/60 border-[#BFDBFE]'
                  }`}
                >
                  <div className="w-8 h-8 rounded-full bg-[#F1F5F9] flex items-center justify-center shrink-0 mt-0.5">
                    <NotifGlyph title={item.title} tone={item.tone} size={17} />
                  </div>
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center justify-between gap-2">
                      <span className="inline-flex items-center gap-1.5 min-w-0">
                        {!item.isRead && <span className="w-2 h-2 rounded-full bg-[#2563EB] shrink-0" />}
                        <span className="text-[13.5px] font-bold text-[#0F172A] truncate">{item.title}</span>
                      </span>
                      <span className="text-[10.5px] text-[#64748B] whitespace-nowrap shrink-0">
                        {formatShortTime(item.createdAtMs)}
                      </span>
                    </div>
                    {item.body && (
                      <div className="text-[12px] text-[#475569] line-clamp-2 mt-0.5">{item.body}</div>
                    )}
                    <div className="flex flex-wrap items-center gap-1.5 mt-1.5">
                      {item.resolution === 'pendingAction' && <StatusPill text="Cần xử lý" tone="amber" />}
                      {item.resolution === 'resolvedOnPC' && <StatusPill text="Đã xử lý từ PC" tone="green" showDot={false} />}
                      {item.level === 'N1' && <StatusPill text="Trong app" tone="gray" showDot={false} />}
                    </div>
                  </div>
                  <ChevronRight className="w-4 h-4 text-[#94A3B8] shrink-0 mt-2" />
                </button>
              ))}
            </div>
          )}
        </>
      )}
    </BottomSheet>
  );
};
