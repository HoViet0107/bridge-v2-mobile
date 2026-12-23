import React, { useMemo, useState } from 'react';
import { Copy, FileText, RefreshCw, Search, X } from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { artifactValidityPalette } from '../core/theme';
import type { MobileArtifactDto } from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import { MarkdownView } from '../components/MarkdownView';
import { BottomSheet, BridgeCard, BusyButton, EmptyStateCard, StatusPill } from '../components/UiAtoms';

export const ArtifactsView: React.FC = () => {
  const store = useBridgeStore();
  const [search, setSearch] = useState('');
  const [selected, setSelected] = useState<MobileArtifactDto | null>(null);
  const [fullContent, setFullContent] = useState<string>('');
  const [loadingDetail, setLoadingDetail] = useState(false);

  const list = useMemo(() => {
    const q = search.trim().toLowerCase();
    const arr = store.state.artifacts;
    if (!q) return arr;
    return arr.filter(
      (a) =>
        a.title.toLowerCase().includes(q) ||
        a.category.toLowerCase().includes(q) ||
        a.task_id.toLowerCase().includes(q) ||
        a.location_ref.toLowerCase().includes(q),
    );
  }, [store.state.artifacts, search]);

  const openArtifact = (art: MobileArtifactDto) => {
    setSelected(art);
    setFullContent(art.summary_md || '');
    setLoadingDetail(true);
    void store.dispatchCommand(
      `art_${art.artifact_id}`,
      'read_artifact_detail',
      { artifact_id: art.artifact_id },
      {
        successToast: '',
        onError: () => setLoadingDetail(false),
        onResponse: (resp) => {
          setLoadingDetail(false);
          const md =
            resp.artifact_content_md ||
            (typeof resp.data?.content_md === 'string' ? resp.data.content_md : '');
          if (md) setFullContent(md);
        },
      },
    );
  };

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto scroll-ios p-3.5 flex flex-col gap-3.5">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-[22px] font-bold text-[#0F172A]">Thành phẩm</h1>
            <p className="text-[12.5px] text-[#475569]">Báo cáo, kế hoạch & tài liệu .bridge/</p>
          </div>
          <BusyButton
            title="Đồng bộ"
            icon={<RefreshCw className="w-3.5 h-3.5" />}
            variant="outline"
            isBusy={store.isActionBusy('sync_docs')}
            onClick={() => void store.dispatchCommand('sync_docs', 'sync_bridge_docs')}
          />
        </div>

        <div className="flex items-center gap-2 px-3 py-2 rounded-xl bg-white border border-[#E2E8F0]">
          <Search className="w-4 h-4 text-[#64748B] shrink-0" />
          <input
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Tìm tên tệp, mã TASK hoặc loại..."
            className="flex-1 text-[13.5px] bg-transparent focus:outline-none"
          />
          {search && (
            <button type="button" onClick={() => setSearch('')}>
              <X className="w-4 h-4 text-[#64748B]" />
            </button>
          )}
        </div>

        {list.length === 0 ? (
          <EmptyStateCard
            icon={<FileText className="w-8 h-8" />}
            title="Chưa có thành phẩm"
            message="Khi agent hoàn thành bước hoặc tạo tài liệu kiểm chứng, thành phẩm sẽ xuất hiện tại đây."
          />
        ) : (
          <div className="flex flex-col gap-2">
            {list.map((art) => {
              const vp = artifactValidityPalette(art.validity_status);
              return (
                <button
                  key={art.artifact_id}
                  type="button"
                  onClick={() => openArtifact(art)}
                  className="w-full text-left bg-white border border-[#E2E8F0] rounded-[14px] p-3 flex flex-col gap-1.5 active:bg-[#F8FAFC]"
                >
                  <div className="flex items-start justify-between gap-2">
                    <span className="text-[14px] font-bold text-[#0F172A] leading-snug">{art.title}</span>
                    <span
                      className="text-[10.5px] font-bold px-2 py-0.5 rounded-full whitespace-nowrap shrink-0"
                      style={{ color: vp.fg, backgroundColor: vp.bg, border: `1px solid ${vp.border}` }}
                    >
                      {vp.label}
                    </span>
                  </div>
                  <div className="text-[11.5px] text-[#64748B] font-mono truncate">
                    {[art.category, art.task_id, art.producer_slot].filter(Boolean).join(' · ')}
                  </div>
                  {art.location_ref && (
                    <div className="text-[11px] font-mono text-[#2563EB] truncate">{art.location_ref}</div>
                  )}
                </button>
              );
            })}
          </div>
        )}
      </div>

      <BottomSheet
        open={Boolean(selected)}
        title={selected?.title || 'Thành phẩm'}
        subtitle={selected?.location_ref || selected?.task_id}
        onClose={() => setSelected(null)}
      >
        {selected && (
          <BridgeCard>
            <div className="flex items-center justify-between gap-2">
              <StatusPill text={selected.category || 'Document'} tone="blue" showDot={false} />
              <button
                type="button"
                onClick={() => store.copyText(fullContent)}
                className="inline-flex items-center gap-1 text-[12px] font-bold text-[#2563EB]"
              >
                <Copy className="w-3.5 h-3.5" />
                Chép
              </button>
            </div>
            {loadingDetail ? (
              <div className="text-[12.5px] text-[#64748B] py-4 text-center">Đang tải nội dung đầy đủ từ PC...</div>
            ) : (
              <MarkdownView content={fullContent || 'Không có nội dung.'} onCopy={(t) => store.copyText(t)} />
            )}
          </BridgeCard>
        )}
      </BottomSheet>
    </div>
  );
};
