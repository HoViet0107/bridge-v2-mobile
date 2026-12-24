import React, { useMemo, useState } from 'react';
import {
  ArrowUpRight,
  Check,
  ChevronLeft,
  Copy,
  FileText,
  Globe,
  RefreshCw,
  ShieldCheck,
} from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { artifactValidityPalette } from '../core/theme';
import type { MobileArtifactDto } from '../core/types';
import { AppRootHeaderBar } from '../components/HeaderBar';
import { MarkdownView } from '../components/MarkdownView';
import {
  BridgeCard,
  BusyButton,
  EmptyStateCard,
  SearchInputBar,
  SlotIdentityChip,
  StatusPill,
} from '../components/UiAtoms';

type ValidityFilter = 'all' | 'valid' | 'pending' | 'invalid';

export const ArtifactsView: React.FC = () => {
  const store = useBridgeStore();
  const [search, setSearch] = useState('');
  const [validityFilter, setValidityFilter] = useState<ValidityFilter>('all');
  const [categoryFilter, setCategoryFilter] = useState<string>('all');
  const [fullContent, setFullContent] = useState<string>('');
  const [loadingDetail, setLoadingDetail] = useState(false);

  const selectedArtifact = useMemo(
    () => store.state.artifacts.find((a) => a.artifact_id === store.selectedArtifactId) ?? null,
    [store.state.artifacts, store.selectedArtifactId],
  );

  const categories = useMemo(() => {
    const set = new Set<string>();
    for (const a of store.state.artifacts) {
      if (a.category) set.add(a.category);
    }
    return ['all', ...Array.from(set).sort()];
  }, [store.state.artifacts]);

  const list = useMemo(() => {
    const q = search.trim().toLowerCase();
    return store.state.artifacts.filter((a) => {
      const vs = (a.validity_status || '').toLowerCase();
      if (validityFilter === 'valid' && !['valid', 'current', 'verified', 'passed', 'hop_le'].some((k) => vs.includes(k))) {
        return false;
      }
      if (validityFilter === 'pending' && !['pending', 'stale', 'update', 'cho'].some((k) => vs.includes(k))) {
        return false;
      }
      if (validityFilter === 'invalid' && !['invalid', 'expired', 'failed', 'het'].some((k) => vs.includes(k))) {
        return false;
      }
      if (categoryFilter !== 'all' && a.category !== categoryFilter) return false;
      if (!q) return true;
      return (
        a.title.toLowerCase().includes(q) ||
        a.category.toLowerCase().includes(q) ||
        a.task_id.toLowerCase().includes(q) ||
        a.location_ref.toLowerCase().includes(q)
      );
    });
  }, [store.state.artifacts, search, validityFilter, categoryFilter]);

  const openArtifact = (art: MobileArtifactDto) => {
    store.setSelectedArtifactId(art.artifact_id);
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

  if (selectedArtifact) {
    return (
      <ArtifactReaderDetail
        artifact={selectedArtifact}
        fullContent={fullContent}
        loading={loadingDetail}
        onBack={() => store.setSelectedArtifactId(null)}
      />
    );
  }

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <AppRootHeaderBar />
      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3 min-w-0">
        <div className="flex items-center justify-between gap-2">
          <div>
            <h1 className="text-[22px] font-bold text-[#0F172A]">Thành phẩm</h1>
            <p className="text-[12.5px] text-[#475569]">Báo cáo, kế hoạch &amp; tài liệu .bridge/</p>
          </div>
          <BusyButton
            title="Đồng bộ"
            icon={<RefreshCw className="w-3.5 h-3.5" />}
            variant="outline"
            isBusy={store.isActionBusy('sync_docs')}
            onClick={() => void store.dispatchCommand('sync_docs', 'sync_bridge_docs')}
          />
        </div>

        <SearchInputBar
          value={search}
          onChange={setSearch}
          placeholder="Tìm tên tệp, mã TASK hoặc loại..."
        />

        {/* Validity Filter Pills */}
        <div className="flex gap-1.5 overflow-x-auto no-scrollbar">
          {[
            { id: 'all' as const, label: 'Tất cả' },
            { id: 'valid' as const, label: 'Hợp lệ' },
            { id: 'pending' as const, label: 'Chờ cập nhật' },
            { id: 'invalid' as const, label: 'Hết hiệu lực' },
          ].map((f) => (
            <button
              key={f.id}
              type="button"
              onClick={() => setValidityFilter(f.id)}
              className={`px-3 py-1.5 rounded-full text-[11.5px] font-semibold border whitespace-nowrap ${
                validityFilter === f.id
                  ? 'bg-[#2563EB] text-white border-[#2563EB]'
                  : 'bg-white text-[#475569] border-[#E2E8F0]'
              }`}
            >
              {f.label}
            </button>
          ))}
        </div>

        {/* Category Filter Pills */}
        {categories.length > 2 && (
          <div className="flex gap-1.5 overflow-x-auto no-scrollbar">
            {categories.map((cat) => (
              <button
                key={cat}
                type="button"
                onClick={() => setCategoryFilter(cat)}
                className={`px-2.5 py-1 rounded-full text-[11px] font-semibold border whitespace-nowrap ${
                  categoryFilter === cat
                    ? 'bg-[#0F172A] text-white border-[#0F172A]'
                    : 'bg-[#F1F5F9] text-[#475569] border-[#E2E8F0]'
                }`}
              >
                {cat === 'all' ? 'Tất cả loại' : cat}
              </button>
            ))}
          </div>
        )}

        {list.length === 0 ? (
          <EmptyStateCard
            icon={<FileText className="w-8 h-8" />}
            title="Chưa có thành phẩm phù hợp"
            message="Khi agent hoàn thành bước hoặc tạo tài liệu kiểm chứng, thành phẩm sẽ xuất hiện tại đây."
            actionLabel={search || validityFilter !== 'all' || categoryFilter !== 'all' ? 'Xóa bộ lọc' : undefined}
            onAction={() => {
              setSearch('');
              setValidityFilter('all');
              setCategoryFilter('all');
            }}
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
                  className="tap-scale shrink-0 w-full text-left bg-white border border-[#E2E8F0] rounded-[14px] p-3 flex flex-col gap-1.5 active:bg-[#F8FAFC]"
                >
                  <div className="flex items-start justify-between gap-2">
                    <span className="text-[14px] font-bold text-[#0F172A] leading-snug min-w-0 break-words [overflow-wrap:anywhere]">{art.title}</span>
                    <span
                      className="text-[10.5px] font-bold px-2 py-0.5 rounded-full whitespace-nowrap shrink-0"
                      style={{ color: vp.fg, backgroundColor: vp.bg, border: `1px solid ${vp.border}` }}
                    >
                      {vp.label}
                    </span>
                  </div>
                  <div className="flex flex-wrap items-center gap-1.5">
                    {art.producer_slot && <SlotIdentityChip slotId={art.producer_slot} compact />}
                    {art.category && <StatusPill text={art.category} tone="blue" showDot={false} />}
                    {art.task_id && <span className="text-[10.5px] font-mono text-[#64748B]">{art.task_id}</span>}
                    {art.updated_at && <span className="text-[10.5px] text-[#94A3B8]">· {art.updated_at}</span>}
                  </div>
                  {art.summary_md && (
                    <div className="text-[12px] text-[#475569] line-clamp-2 leading-snug">
                      {art.summary_md.replace(/[#`*]/g, '').trim()}
                    </div>
                  )}
                  {art.location_ref && (
                    <div className="text-[11px] font-mono text-[#2563EB] truncate">{art.location_ref}</div>
                  )}
                </button>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
};

const ArtifactReaderDetail: React.FC<{
  artifact: MobileArtifactDto;
  fullContent: string;
  loading: boolean;
  onBack: () => void;
}> = ({ artifact, fullContent, loading, onBack }) => {
  const store = useBridgeStore();
  const [showVi, setShowVi] = useState(false);
  const vp = artifactValidityPalette(artifact.validity_status);

  const isCarbonVerification =
    artifact.producer_slot.toLowerCase().includes('carbon') ||
    artifact.category.toLowerCase().includes('verify') ||
    artifact.artifact_type.toLowerCase().includes('verification');

  const displayBody = showVi && artifact.translated_vi ? artifact.translated_vi : fullContent;

  return (
    <div className="flex flex-col h-full bg-[#F7F8FA]">
      <div className="sticky top-0 z-20 bg-white border-b border-[#E2E8F0] safe-pt">
        <div className="h-[52px] px-2 flex items-center gap-2">
          <button
            type="button"
            onClick={onBack}
            className="inline-flex items-center gap-0.5 px-1.5 h-10 text-[#2563EB] font-semibold text-[14.5px] shrink-0"
          >
            <ChevronLeft className="w-5 h-5" />
            Quay lại
          </button>
          <span className="text-[15px] font-bold text-[#0F172A] truncate flex-1">{artifact.title}</span>
        </div>
      </div>

      <div className="flex-1 overflow-y-auto overflow-x-hidden scroll-ios p-3.5 flex flex-col gap-3 min-w-0">
        <BridgeCard>
          <div className="flex flex-wrap items-center gap-1.5">
            {artifact.producer_slot && <SlotIdentityChip slotId={artifact.producer_slot} compact />}
            <span
              className="text-[10.5px] font-bold px-2 py-0.5 rounded-full whitespace-nowrap"
              style={{ color: vp.fg, backgroundColor: vp.bg, border: `1px solid ${vp.border}` }}
            >
              {vp.label}
            </span>
            {artifact.category && <StatusPill text={artifact.category} tone="blue" showDot={false} />}
          </div>
          <div className="text-[15px] font-bold text-[#0F172A] leading-snug">{artifact.title}</div>
          <div className="text-[11.5px] font-mono text-[#64748B]">
            {[artifact.task_id, artifact.updated_at].filter(Boolean).join(' · ')}
          </div>
          {artifact.location_ref && (
            <div className="flex items-center gap-2 p-2 rounded-lg bg-[#F1F5F9]">
              <span className="text-[11px] font-mono text-[#2563EB] break-all flex-1">{artifact.location_ref}</span>
              <button
                type="button"
                onClick={() => store.copyText(artifact.location_ref, 'Đã chép đường dẫn.', `art_loc_${artifact.artifact_id}`)}
                className="text-[#475569] shrink-0 p-1"
              >
                {store.copiedKey === `art_loc_${artifact.artifact_id}` ? (
                  <Check className="w-3.5 h-3.5 text-[#16A34A]" />
                ) : (
                  <Copy className="w-3.5 h-3.5" />
                )}
              </button>
            </div>
          )}
        </BridgeCard>

        {isCarbonVerification && (
          <BridgeCard bg="#F0FDF4" border="#BBF7D0">
            <div className="flex items-start gap-2">
              <ShieldCheck className="w-4 h-4 text-[#16A34A] shrink-0 mt-0.5" />
              <div className="min-w-0 flex-1 text-[12px] text-[#0F172A]">
                <div className="font-bold text-[#15803D]">Bằng chứng kiểm chứng độc lập (Carbon)</div>
                <div className="text-[#334155] mt-0.5">
                  Tài liệu này là kết quả kiểm chứng kỹ thuật. Quyền nghiệm thu cuối cùng vẫn thuộc về bạn tại màn hình Quy trình.
                </div>
              </div>
            </div>
            {artifact.task_id && (
              <button
                type="button"
                onClick={() => store.navigateToWorkflowStep(artifact.task_id)}
                className="w-full py-2 rounded-xl bg-white border border-[#86EFAC] text-[12px] font-bold text-[#15803D] inline-flex items-center justify-center gap-1"
              >
                <ArrowUpRight className="w-3.5 h-3.5" />
                Mở Quy trình {artifact.task_id}
              </button>
            )}
          </BridgeCard>
        )}

        <div className="grid grid-cols-2 gap-2">
          <BusyButton
            title={store.copiedKey === `art_cp_${artifact.artifact_id}` ? 'Đã chép' : 'Chép nội dung'}
            icon={
              store.copiedKey === `art_cp_${artifact.artifact_id}` ? (
                <Check className="w-4 h-4 text-[#16A34A]" />
              ) : (
                <Copy className="w-4 h-4" />
              )
            }
            variant="outline"
            onClick={() =>
              store.copyText(displayBody || '', 'Đã chép nội dung thành phẩm.', `art_cp_${artifact.artifact_id}`)
            }
          />
          <BusyButton
            title={artifact.translated_vi && showVi ? 'Xem bản gốc' : 'Dịch tiếng Việt'}
            icon={<Globe className="w-4 h-4" />}
            variant="primary"
            isBusy={Boolean(artifact.is_translating) || store.isActionBusy(`tr_art_${artifact.artifact_id}`)}
            onClick={() => {
              if (artifact.translated_vi) {
                setShowVi((v) => !v);
              } else {
                setShowVi(true);
                void store.dispatchCommand(`tr_art_${artifact.artifact_id}`, 'translate_text', {
                  source_key: artifact.translation_key || `art:${artifact.artifact_id}`,
                  text: fullContent,
                });
              }
            }}
          />
        </div>

        <BridgeCard>
          {loading ? (
            <div className="text-[12.5px] text-[#64748B] py-6 text-center">
              Đang tải nội dung đầy đủ từ PC...
            </div>
          ) : (
            <MarkdownView content={displayBody || 'Không có nội dung.'} onCopy={(t) => store.copyText(t)} />
          )}
        </BridgeCard>
      </div>
    </div>
  );
};
