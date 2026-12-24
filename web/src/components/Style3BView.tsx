import React, { useMemo, useState } from 'react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import {
  Check,
  CheckCircle2,
  ChevronDown,
  ChevronUp,
  Copy,
  Eye,
  FileCode2,
  Folder,
  Hash,
  Info,
  Loader2,
  Maximize2,
  MoveHorizontal,
  Table2,
} from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { toneColors } from '../core/theme';
import { BottomSheet, StatusPill } from './UiAtoms';

export interface FileRefItem {
  id: string;
  fileName: string;
  folderPath: string;
  workspaceRelativePath: string;
  fullRawPath: string;
  lineAnchor: string;
  sha256: string;
}

interface TableBlock {
  kind: 'table';
  headers: string[];
  rows: string[][];
}

interface CodeBlock {
  kind: 'code';
  lang: string;
  code: string;
}

interface MdBlock {
  kind: 'markdown';
  content: string;
}

interface HashTableBlock {
  kind: 'hash_table';
  title: string;
  items: FileRefItem[];
}

type DocBlock = MdBlock | CodeBlock | TableBlock | HashTableBlock;

interface CalloutInfo {
  label: string;
  body: string;
  tone: string;
}

interface ParsedStyle3B {
  verdictLabel: string;
  verdictTone: string;
  verdictNote: string;
  metrics: string[];
  blocks: DocBlock[];
  referencedFiles: FileRefItem[];
  callout: CalloutInfo | null;
}

const VERDICT_RE = /^\s*(?:\*{1,2})?(?:VERDICT|KẾT QUẢ KIỂM CHỨNG|PHÁN QUYẾT)(?:\*{1,2})?\s*:\s*(?:\*{1,2})?(PASS|APPROVE|APPROVED|REVISE|BLOCKED|FAIL|FAILED|REJECT|REJECTED)(?:\*{1,2})?(?:\s*[—–\-:]\s*(.+))?$/i;
const METRIC_RE = /\b(\d+\s*\/\s*\d+\s+(?:passed|pass|đạt|bước|steps|checks|tests|tệp|files))\b/gi;
const HASH_LINE_RE = /^\s*[-*•]?\s*`?([A-Za-z0-9_.\-\\/]+(?:\.[A-Za-z0-9]+))`?\s*[:=]\s*`?([a-f0-9]{40,64})`?\s*$/i;
const CALLOUT_RE = /^\s*(?:\*{1,2})?(Yêu cầu từ [^:\n]{2,40}|Kết luận|Hành động tiếp theo|Cần quyết định|Next action)(?:\*{1,2})?\s*:\s*(.+)$/i;
const FILE_LINK_RE = /\[([^\]\n]+)\]\(((?:file:\/\/\/|[A-Za-z]:[\\/]|[./]?[\w\-]+[\\/])[^)\s]+)\)/g;

function normalizeFilePath(rawHref: string): {
  fullRawPath: string;
  workspaceRelativePath: string;
  fileName: string;
  folderPath: string;
  lineAnchor: string;
} {
  let clean = rawHref.trim();
  let lineAnchor = '';

  const hashIdx = clean.indexOf('#');
  if (hashIdx >= 0) {
    const frag = clean.slice(hashIdx + 1);
    clean = clean.slice(0, hashIdx);
    const m = frag.match(/^L(\d+)(?:-L?(\d+))?$/i);
    if (m) {
      lineAnchor = m[2] ? `L${m[1]}–${m[2]}` : `L${m[1]}`;
    } else if (frag) {
      lineAnchor = frag.slice(0, 14);
    }
  }

  try {
    clean = decodeURIComponent(clean);
  } catch {
    // keep raw if malformed percent encoding
  }

  clean = clean.replace(/^file:\/\/\/?/i, '');
  const fullRawPath = clean;
  const slashNorm = clean.replace(/\\/g, '/').replace(/^\/+([A-Za-z]:\/)/, '$1');

  // Trim absolute Windows/Unix prefixes down to workspace-relative path when common roots exist
  let rel = slashNorm;
  const markerMatches = ['src/', 'scripts/', 'BridgeMobile/', 'web/', 'docs/', 'tests/', 'packages/', 'apps/'];
  for (const mk of markerMatches) {
    const idx = slashNorm.toLowerCase().indexOf('/' + mk.toLowerCase());
    if (idx >= 0) {
      rel = slashNorm.slice(idx + 1);
      break;
    }
  }
  if (rel === slashNorm && /^[A-Za-z]:\//.test(rel)) {
    const parts = rel.split('/');
    rel = parts.slice(Math.max(0, parts.length - 3)).join('/');
  }

  const lastSlash = rel.lastIndexOf('/');
  const fileName = lastSlash >= 0 ? rel.slice(lastSlash + 1) : rel;
  const folderPath = lastSlash >= 0 ? rel.slice(0, lastSlash + 1) : '';
  return { fullRawPath, workspaceRelativePath: rel, fileName: fileName || rel, folderPath, lineAnchor };
}

function splitTableRow(line: string): string[] {
  let trimmed = line.trim();
  if (trimmed.startsWith('|')) trimmed = trimmed.slice(1);
  if (trimmed.endsWith('|')) trimmed = trimmed.slice(0, -1);
  const cells: string[] = [];
  let cur = '';
  for (let i = 0; i < trimmed.length; i++) {
    const ch = trimmed[i];
    if (ch === '\\' && trimmed[i + 1] === '|') {
      cur += '|';
      i++;
    } else if (ch === '|') {
      cells.push(cur.trim());
      cur = '';
    } else {
      cur += ch;
    }
  }
  cells.push(cur.trim());
  return cells;
}

function isTableSeparator(line: string): boolean {
  const t = line.trim();
  if (!t.includes('|') && !t.includes('-')) return false;
  const cells = splitTableRow(t);
  return cells.length >= 2 && cells.every((c) => /^:?-{2,}:?$/.test(c.trim()));
}

function verdictMeta(word: string): { label: string; tone: string } {
  const w = word.toUpperCase();
  if (w === 'PASS' || w === 'APPROVE' || w === 'APPROVED') return { label: `VERDICT: ${w}`, tone: 'green' };
  if (w === 'REVISE' || w === 'BLOCKED') return { label: `VERDICT: ${w}`, tone: 'amber' };
  return { label: `VERDICT: ${w}`, tone: 'red' };
}

function stripRawFileLinks(text: string, collector: FileRefItem[], seen: Set<string>): string {
  return text.replace(FILE_LINK_RE, (_full, label: string, href: string) => {
    const info = normalizeFilePath(href);
    const dedupKey = `${info.workspaceRelativePath.toLowerCase()}#${info.lineAnchor}`;
    if (!seen.has(dedupKey)) {
      seen.add(dedupKey);
      collector.push({
        id: dedupKey,
        fileName: info.fileName,
        folderPath: info.folderPath,
        workspaceRelativePath: info.workspaceRelativePath,
        fullRawPath: info.fullRawPath,
        lineAnchor: info.lineAnchor,
        sha256: '',
      });
    }
    const cleanLabel = label.trim().replace(/^`|`$/g, '');
    return `\`${cleanLabel || info.fileName}\``;
  });
}

function parseStyle3BDocument(raw: string): ParsedStyle3B {
  const metrics: string[] = [];
  const metricSeen = new Set<string>();
  const metricHits = raw.match(METRIC_RE) || [];
  for (const m of metricHits) {
    const clean = m.replace(/\s+/g, ' ').trim();
    if (!metricSeen.has(clean.toLowerCase())) {
      metricSeen.add(clean.toLowerCase());
      metrics.push(clean);
      if (metrics.length >= 4) break;
    }
  }

  const lines = raw.replace(/\r\n/g, '\n').split('\n');
  let verdictLabel = '';
  let verdictTone = 'gray';
  let verdictNote = '';
  let callout: CalloutInfo | null = null;
  const blocks: DocBlock[] = [];
  const referencedFiles: FileRefItem[] = [];
  const refSeen = new Set<string>();

  let mdBuf: string[] = [];
  let hashBuf: FileRefItem[] = [];

  const flushMd = () => {
    const text = mdBuf.join('\n').trim();
    mdBuf = [];
    if (!text) return;
    const cleaned = stripRawFileLinks(text, referencedFiles, refSeen);
    blocks.push({ kind: 'markdown', content: cleaned });
  };

  const flushHashes = () => {
    if (hashBuf.length === 0) return;
    blocks.push({
      kind: 'hash_table',
      title: `Tệp & Mã băm SHA-256 (${hashBuf.length})`,
      items: hashBuf,
    });
    hashBuf = [];
  };

  let i = 0;
  while (i < lines.length) {
    const line = lines[i];

    // 1. Fenced code block
    const fenceMatch = line.match(/^\s*```([\w+\-#.]*)\s*$/);
    if (fenceMatch) {
      flushMd();
      flushHashes();
      const lang = (fenceMatch[1] || '').trim().toUpperCase() || 'CODE';
      const codeLines: string[] = [];
      i++;
      while (i < lines.length && !/^\s*```\s*$/.test(lines[i])) {
        codeLines.push(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      blocks.push({ kind: 'code', lang, code: codeLines.join('\n') });
      continue;
    }

    // 2. Verdict line
    const vMatch = line.match(VERDICT_RE);
    if (vMatch && !verdictLabel) {
      flushMd();
      flushHashes();
      const meta = verdictMeta(vMatch[1]);
      verdictLabel = meta.label;
      verdictTone = meta.tone;
      verdictNote = (vMatch[2] || '').trim();
      i++;
      continue;
    }

    // 3. Dedicated path: sha256 line
    const hMatch = line.match(HASH_LINE_RE);
    if (hMatch) {
      flushMd();
      const info = normalizeFilePath(hMatch[1]);
      hashBuf.push({
        id: `hash:${info.workspaceRelativePath}:${hMatch[2].slice(0, 8)}`,
        fileName: info.fileName,
        folderPath: info.folderPath,
        workspaceRelativePath: info.workspaceRelativePath,
        fullRawPath: info.fullRawPath,
        lineAnchor: '',
        sha256: hMatch[2].toLowerCase(),
      });
      i++;
      continue;
    } else if (hashBuf.length > 0 && line.trim() !== '') {
      flushHashes();
    }

    // 4. GFM Markdown table
    if (line.includes('|') && i + 1 < lines.length && isTableSeparator(lines[i + 1])) {
      flushMd();
      flushHashes();
      const headers = splitTableRow(line).map((c) => stripRawFileLinks(c, referencedFiles, refSeen));
      const rows: string[][] = [];
      i += 2;
      while (i < lines.length && lines[i].trim() !== '' && lines[i].includes('|')) {
        const rawCells = splitTableRow(lines[i]);
        const normalized = headers.map((_, idx) => stripRawFileLinks(rawCells[idx] ?? '', referencedFiles, refSeen));
        rows.push(normalized);
        i++;
      }
      blocks.push({ kind: 'table', headers, rows });
      continue;
    }

    // 5. Conclusion / action callout (only capture if near bottom or explicit Yêu cầu từ ...)
    const cMatch = line.match(CALLOUT_RE);
    if (cMatch && (i >= lines.length - 6 || /^yêu cầu từ/i.test(cMatch[1]))) {
      flushMd();
      flushHashes();
      const label = cMatch[1].trim();
      const body = stripRawFileLinks(cMatch[2].trim(), referencedFiles, refSeen);
      let tone = 'blue';
      if (/fail|lỗi|block|từ chối/i.test(label + ' ' + body)) tone = 'red';
      else if (/cần|chờ|quyết định|revise/i.test(label + ' ' + body)) tone = 'amber';
      else if (/pass|đạt|approve|hoàn tất/i.test(label)) tone = 'green';
      callout = { label, body, tone };
      i++;
      continue;
    }

    mdBuf.push(line);
    i++;
  }

  flushMd();
  flushHashes();

  if (!callout && verdictNote) {
    callout = {
      label: verdictTone === 'red' ? 'Yêu cầu từ FAIL' : verdictTone === 'amber' ? 'Ghi chú phán quyết' : 'Kết luận',
      body: stripRawFileLinks(verdictNote, referencedFiles, refSeen),
      tone: verdictTone,
    };
  }

  return { verdictLabel, verdictTone, verdictNote, metrics, blocks, referencedFiles, callout };
}

const InlineMd: React.FC<{ text: string }> = ({ text }) => (
  <ReactMarkdown
    remarkPlugins={[remarkGfm]}
    components={{
      p: ({ children }) => <>{children}</>,
      a: ({ href, children }) => (
        <a href={href} target="_blank" rel="noopener noreferrer" className="text-[#2563EB] underline break-all">
          {children}
        </a>
      ),
    }}
  >
    {text}
  </ReactMarkdown>
);

const FileReferenceTableCard: React.FC<{
  title: string;
  items: FileRefItem[];
  onCopy: (text: string, label: string, key: string) => void;
  copiedKey: string;
  onPreviewFile: (item: FileRefItem) => void;
}> = ({ title, items, onCopy, copiedKey, onPreviewFile }) => {
  const [expandedId, setExpandedId] = useState<string | null>(null);
  if (items.length === 0) return null;

  return (
    <div className="shrink-0 rounded-xl border border-[#CBD5E1] bg-white overflow-hidden">
      <div className="flex items-center justify-between gap-2 px-3 py-2 bg-[#F1F5F9] border-b border-[#E2E8F0]">
        <span className="text-[11.5px] font-bold text-[#0F172A] truncate">{title}</span>
        <span className="text-[10.5px] text-[#64748B] shrink-0">Chạm dòng xem chi tiết</span>
      </div>
      <div className="divide-y divide-[#E2E8F0]">
        {items.map((item) => {
          const isOpen = expandedId === item.id;
          const shortHash = item.sha256 ? `${item.sha256.slice(0, 6)}..${item.sha256.slice(-4)}` : '';
          const pathCopyKey = `fpath:${item.id}`;
          const hashCopyKey = `fhash:${item.id}`;
          return (
            <div key={item.id} className="flex flex-col">
              <button
                type="button"
                onClick={() => setExpandedId(isOpen ? null : item.id)}
                className="w-full flex items-stretch text-left active:bg-[#F8FAFC] transition-colors"
              >
                <div className="flex-1 min-w-0 px-3 py-2.5 flex items-start gap-2">
                  <FileCode2 className="w-4 h-4 text-[#2563EB] shrink-0 mt-0.5" />
                  <div className="min-w-0">
                    <div className="text-[12.5px] font-bold text-[#0F172A] break-all leading-snug">
                      {item.fileName}
                    </div>
                    {item.folderPath && (
                      <div className="text-[10.5px] text-[#64748B] font-mono break-all flex items-center gap-1 mt-0.5">
                        <Folder className="w-2.5 h-2.5 shrink-0" />
                        <span className="truncate">{item.folderPath}</span>
                      </div>
                    )}
                  </div>
                </div>
                <div className="w-[116px] shrink-0 border-l border-[#E2E8F0] px-2.5 py-2.5 flex items-center justify-end gap-1">
                  {shortHash ? (
                    <span className="inline-flex items-center gap-1 text-[10.5px] font-mono font-semibold text-[#15803D]">
                      <CheckCircle2 className="w-3 h-3 shrink-0" />
                      {shortHash}
                    </span>
                  ) : item.lineAnchor ? (
                    <span className="text-[11px] font-mono font-semibold text-[#2563EB]">{item.lineAnchor}</span>
                  ) : (
                    <span className="text-[10.5px] font-semibold text-[#475569]">Chi tiết</span>
                  )}
                  {isOpen ? (
                    <ChevronUp className="w-3.5 h-3.5 text-[#64748B] shrink-0" />
                  ) : (
                    <ChevronDown className="w-3.5 h-3.5 text-[#64748B] shrink-0" />
                  )}
                </div>
              </button>

              {isOpen && (
                <div className="px-3 py-2.5 bg-[#EFF6FF]/60 border-t border-[#DBEAFE] flex flex-col gap-2">
                  <div>
                    <div className="text-[10px] font-bold uppercase tracking-wide text-[#64748B]">
                      Đường dẫn đầy đủ
                    </div>
                    <div className="text-[11.5px] font-mono text-[#0F172A] break-all mt-0.5">
                      {item.workspaceRelativePath || item.fullRawPath}
                    </div>
                  </div>
                  {item.sha256 && (
                    <div>
                      <div className="text-[10px] font-bold uppercase tracking-wide text-[#64748B] flex items-center gap-1">
                        <Hash className="w-2.5 h-2.5" />
                        SHA-256
                      </div>
                      <div className="text-[10.5px] font-mono text-[#15803D] break-all mt-0.5">{item.sha256}</div>
                    </div>
                  )}
                  <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
                    <button
                      type="button"
                      onClick={() =>
                        onCopy(
                          item.workspaceRelativePath || item.fullRawPath,
                          'Đã chép đường dẫn tệp.',
                          pathCopyKey,
                        )
                      }
                      className="px-2.5 py-1.5 rounded-lg bg-white border border-[#CBD5E1] text-[11px] font-semibold text-[#0F172A] inline-flex items-center gap-1"
                    >
                      {copiedKey === pathCopyKey ? (
                        <Check className="w-3 h-3 text-[#16A34A]" />
                      ) : (
                        <Copy className="w-3 h-3 text-[#475569]" />
                      )}
                      {copiedKey === pathCopyKey ? 'Đã chép' : 'Chép đường dẫn'}
                    </button>
                    {item.sha256 && (
                      <button
                        type="button"
                        onClick={() => onCopy(item.sha256, 'Đã chép mã băm SHA-256.', hashCopyKey)}
                        className="px-2.5 py-1.5 rounded-lg bg-white border border-[#CBD5E1] text-[11px] font-semibold text-[#0F172A] inline-flex items-center gap-1"
                      >
                        {copiedKey === hashCopyKey ? (
                          <Check className="w-3 h-3 text-[#16A34A]" />
                        ) : (
                          <Hash className="w-3 h-3 text-[#475569]" />
                        )}
                        {copiedKey === hashCopyKey ? 'Đã chép' : 'Chép Hash'}
                      </button>
                    )}
                    <button
                      type="button"
                      onClick={() => onPreviewFile(item)}
                      className="px-2.5 py-1.5 rounded-lg bg-[#2563EB] text-white text-[11px] font-semibold inline-flex items-center gap-1"
                    >
                      <Eye className="w-3 h-3" />
                      Xem tệp
                    </button>
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
};

const ResponsiveTableBlock: React.FC<{
  headers: string[];
  rows: string[][];
}> = ({ headers, rows }) => {
  const [expanded, setExpanded] = useState(false);

  if (headers.length === 2) {
    return (
      <div className="shrink-0 w-full max-w-full min-w-0 rounded-xl border border-[#E2E8F0] bg-white overflow-hidden">
        <div className="grid grid-cols-[minmax(92px,35%)_1fr] bg-[#F1F5F9] border-b border-[#E2E8F0]">
          {headers.map((h, idx) => (
            <div
              key={idx}
              className={`px-2.5 py-2 text-[11.5px] font-bold text-[#0F172A] break-words ${
                idx === 1 ? 'border-l border-[#E2E8F0]' : ''
              }`}
            >
              <InlineMd text={h} />
            </div>
          ))}
        </div>
        <div className="divide-y divide-[#E2E8F0]">
          {rows.map((r, rIdx) => (
            <div
              key={rIdx}
              className={`grid grid-cols-[minmax(92px,35%)_1fr] ${rIdx % 2 === 1 ? 'bg-[#F8FAFC]' : 'bg-white'}`}
            >
              <div className="px-2.5 py-2 text-[12px] font-semibold text-[#0F172A] break-words">
                <InlineMd text={r[0] ?? ''} />
              </div>
              <div className="px-2.5 py-2 text-[12px] text-[#334155] border-l border-[#E2E8F0] break-words">
                <InlineMd text={r[1] ?? ''} />
              </div>
            </div>
          ))}
        </div>
      </div>
    );
  }

  return (
    <div className="shrink-0 w-full max-w-full min-w-0 rounded-xl border border-[#E2E8F0] bg-white overflow-hidden">
      <div className="flex items-center justify-between gap-2 px-3 py-1.5 bg-[#F1F5F9] border-b border-[#E2E8F0]">
        <span className="inline-flex items-center gap-1 text-[10.5px] font-semibold text-[#475569]">
          <MoveHorizontal className="w-3.5 h-3.5 text-[#2563EB]" />
          Vuốt ngang xem đủ {headers.length} cột
        </span>
        <button
          type="button"
          onClick={() => setExpanded(true)}
          className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-white border border-[#CBD5E1] text-[10.5px] font-bold text-[#2563EB]"
        >
          <Maximize2 className="w-3 h-3" />
          Mở rộng
        </button>
      </div>
      <div className="overflow-x-auto scroll-ios">
        <table className="border-collapse w-max min-w-full text-[12px]">
          <thead>
            <tr className="bg-[#F8FAFC] border-b border-[#E2E8F0]">
              {headers.map((h, idx) => (
                <th
                  key={idx}
                  className="px-2.5 py-2 text-left font-bold text-[#0F172A] whitespace-nowrap border-r last:border-r-0 border-[#E2E8F0]"
                >
                  <InlineMd text={h} />
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.map((r, rIdx) => (
              <tr key={rIdx} className={rIdx % 2 === 1 ? 'bg-[#F8FAFC]' : 'bg-white'}>
                {headers.map((_, cIdx) => (
                  <td
                    key={cIdx}
                    className="px-2.5 py-2 text-left align-top text-[#334155] min-w-[120px] max-w-[320px] whitespace-normal break-words border-t border-r last:border-r-0 border-[#E2E8F0]"
                  >
                    <InlineMd text={r[cIdx] ?? ''} />
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <BottomSheet
        open={expanded}
        title={`Bảng chi tiết (${headers.length} cột · ${rows.length} dòng)`}
        subtitle="Vuốt ngang hoặc dọc để xem đầy đủ nội dung"
        onClose={() => setExpanded(false)}
      >
        <div className="rounded-xl border border-[#E2E8F0] bg-white overflow-x-auto scroll-ios">
          <table className="border-collapse w-max min-w-full text-[12.5px]">
            <thead>
              <tr className="bg-[#F1F5F9] border-b border-[#E2E8F0]">
                {headers.map((h, idx) => (
                  <th
                    key={idx}
                    className="px-3 py-2.5 text-left font-bold text-[#0F172A] whitespace-nowrap border-r last:border-r-0 border-[#E2E8F0]"
                  >
                    <div className="inline-flex items-center gap-1">
                      {idx === 0 && <Table2 className="w-3.5 h-3.5 text-[#2563EB]" />}
                      <InlineMd text={h} />
                    </div>
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((r, rIdx) => (
                <tr key={rIdx} className={rIdx % 2 === 1 ? 'bg-[#F8FAFC]' : 'bg-white'}>
                  {headers.map((_, cIdx) => (
                    <td
                      key={cIdx}
                      className="px-3 py-2.5 text-left align-top text-[#334155] min-w-[140px] max-w-[360px] whitespace-normal break-words border-t border-r last:border-r-0 border-[#E2E8F0]"
                    >
                      <InlineMd text={r[cIdx] ?? ''} />
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </BottomSheet>
    </div>
  );
};

export const Style3BView: React.FC<{
  content: string;
  onCopy?: (text: string) => void;
  className?: string;
}> = ({ content, onCopy, className = '' }) => {
  const store = useBridgeStore();
  const [previewItem, setPreviewItem] = useState<FileRefItem | null>(null);
  const [previewContent, setPreviewContent] = useState<string>('');
  const [previewLoading, setPreviewLoading] = useState(false);

  const parsed = useMemo(() => parseStyle3BDocument(content || ''), [content]);

  if (!content) return null;

  const handleCopy = (text: string, label: string, key: string) => {
    if (onCopy) {
      onCopy(text);
    }
    store.copyText(text, label, key);
  };

  const handlePreviewFile = (item: FileRefItem) => {
    setPreviewItem(item);
    setPreviewContent('');
    setPreviewLoading(true);
    void store.dispatchCommand(
      `preview_file_${item.fileName}`,
      'read_artifact_detail',
      { location_ref: item.workspaceRelativePath || item.fullRawPath },
      {
        suppressErrorToast: true,
        onResponse: (resp) => {
          setPreviewLoading(false);
          if (resp.ok && resp.artifact_content_md) {
            setPreviewContent(resp.artifact_content_md);
          } else {
            setPreviewContent(
              resp.error || 'Chưa tải được nội dung tệp từ PC. Bạn có thể chép đường dẫn để mở trên máy tính.',
            );
          }
        },
        onError: (err) => {
          setPreviewLoading(false);
          setPreviewContent(err || 'Không thể kết nối PC để đọc tệp.');
        },
      },
    );
  };

  const calloutPalette = parsed.callout ? toneColors(parsed.callout.tone) : null;

  return (
    <div className={`w-full max-w-full min-w-0 flex flex-col gap-2.5 text-[13.5px] leading-[1.52] text-[#0F172A] break-words [overflow-wrap:anywhere] ${className}`}>
      {(parsed.verdictLabel || parsed.metrics.length > 0) && (
        <div className="flex flex-wrap items-center gap-1.5">
          {parsed.verdictLabel && <StatusPill text={parsed.verdictLabel} tone={parsed.verdictTone} />}
          {parsed.metrics.map((m) => (
            <span
              key={m}
              className="px-2 py-0.5 rounded-full text-[10.5px] font-bold bg-[#F1F5F9] text-[#334155] border border-[#E2E8F0]"
            >
              {m}
            </span>
          ))}
        </div>
      )}

      {parsed.blocks.map((blk, idx) => {
        if (blk.kind === 'code') {
          const codeKey = `code:${idx}:${blk.code.length}`;
          return (
            <div key={idx} className="shrink-0 w-full max-w-full min-w-0 rounded-xl border border-[#E2E8F0] bg-[#F1F5F9] overflow-hidden">
              <div className="flex items-center justify-between gap-2 px-3 py-1.5 bg-[#E2E8F0]/65 border-b border-[#CBD5E1]/70">
                <span className="text-[10.5px] font-mono font-bold text-[#334155]">{blk.lang}</span>
                <button
                  type="button"
                  onClick={() => store.copyText(blk.code, 'Đã sao chép đoạn mã.', codeKey)}
                  className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-white border border-[#CBD5E1] text-[10.5px] font-semibold text-[#0F172A]"
                >
                  {store.copiedKey === codeKey ? (
                    <Check className="w-3 h-3 text-[#16A34A]" />
                  ) : (
                    <Copy className="w-3 h-3 text-[#475569]" />
                  )}
                  {store.copiedKey === codeKey ? 'Đã chép' : 'Chép mã'}
                </button>
              </div>
              <pre className="m-0 p-3 overflow-x-auto scroll-ios text-[11.8px] leading-relaxed font-mono text-[#0F172A] bg-transparent border-0">
                <code>{blk.code}</code>
              </pre>
            </div>
          );
        }

        if (blk.kind === 'table') {
          return <ResponsiveTableBlock key={idx} headers={blk.headers} rows={blk.rows} />;
        }

        if (blk.kind === 'hash_table') {
          return (
            <FileReferenceTableCard
              key={idx}
              title={blk.title}
              items={blk.items}
              onCopy={handleCopy}
              copiedKey={store.copiedKey}
              onPreviewFile={handlePreviewFile}
            />
          );
        }

        return (
          <div key={idx} className="bridge-md">
            <ReactMarkdown
              remarkPlugins={[remarkGfm]}
              components={{
                a: ({ href, children }) => (
                  <a href={href} target="_blank" rel="noopener noreferrer">
                    {children}
                  </a>
                ),
              }}
            >
              {blk.content}
            </ReactMarkdown>
          </div>
        );
      })}

      {parsed.referencedFiles.length > 0 && (
        <FileReferenceTableCard
          title={`Tệp dẫn chiếu trong nội dung (${parsed.referencedFiles.length})`}
          items={parsed.referencedFiles}
          onCopy={handleCopy}
          copiedKey={store.copiedKey}
          onPreviewFile={handlePreviewFile}
        />
      )}

      {parsed.callout && calloutPalette && (
        <div
          className="shrink-0 rounded-xl px-3 py-2.5 flex items-start gap-2 text-[12.5px] leading-snug"
          style={{
            backgroundColor: calloutPalette.bg,
            border: `1px solid ${calloutPalette.border}`,
            color: calloutPalette.fg,
          }}
        >
          <Info className="w-4 h-4 shrink-0 mt-0.5" />
          <div className="min-w-0">
            <span className="font-bold">{parsed.callout.label}: </span>
            <span className="text-[#0F172A] font-medium">{parsed.callout.body}</span>
          </div>
        </div>
      )}

      <BottomSheet
        open={Boolean(previewItem)}
        title={previewItem?.fileName || 'Xem tệp'}
        subtitle={previewItem?.workspaceRelativePath || previewItem?.fullRawPath}
        onClose={() => setPreviewItem(null)}
        footer={
          previewItem ? (
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() =>
                  store.copyText(
                    previewItem.workspaceRelativePath || previewItem.fullRawPath,
                    'Đã chép đường dẫn tệp.',
                    `sheet-copy:${previewItem.id}`,
                  )
                }
                className="flex-1 py-2.5 rounded-xl bg-white border border-[#CBD5E1] text-[12.5px] font-bold text-[#0F172A] inline-flex items-center justify-center gap-1.5"
              >
                <Copy className="w-3.5 h-3.5" />
                Chép đường dẫn
              </button>
              {previewContent && (
                <button
                  type="button"
                  onClick={() => store.copyText(previewContent, 'Đã chép nội dung tệp.')}
                  className="flex-1 py-2.5 rounded-xl bg-[#2563EB] text-white text-[12.5px] font-bold inline-flex items-center justify-center gap-1.5"
                >
                  <Copy className="w-3.5 h-3.5" />
                  Chép nội dung
                </button>
              )}
            </div>
          ) : undefined
        }
      >
        {previewLoading ? (
          <div className="py-10 flex items-center justify-center gap-2 text-[13px] text-[#475569]">
            <Loader2 className="w-4 h-4 animate-spin text-[#2563EB]" />
            Đang tải nội dung tệp từ PC...
          </div>
        ) : (
          <div className="rounded-xl bg-white border border-[#E2E8F0] p-3">
            <pre className="m-0 text-[11.5px] font-mono whitespace-pre-wrap break-words text-[#0F172A]">
              {previewContent}
            </pre>
          </div>
        )}
      </BottomSheet>
    </div>
  );
};
