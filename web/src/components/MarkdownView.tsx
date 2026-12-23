import React from 'react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import { Check, Copy } from 'lucide-react';

export const MarkdownView: React.FC<{
  content: string;
  onCopy?: (text: string) => void;
  className?: string;
}> = ({ content, onCopy, className = '' }) => {
  const [copiedIdx, setCopiedIdx] = React.useState<string | null>(null);

  if (!content) return null;

  return (
    <div className={`bridge-md ${className}`}>
      <ReactMarkdown
        remarkPlugins={[remarkGfm]}
        components={{
          table: ({ children }) => (
            <div className="bridge-md-table-wrap">
              <table>{children}</table>
            </div>
          ),
          pre: ({ children }) => {
            const raw = extractText(children);
            const key = raw.slice(0, 32) + raw.length;
            return (
              <div className="relative group">
                <pre>{children}</pre>
                {onCopy && raw && (
                  <button
                    type="button"
                    onClick={() => {
                      onCopy(raw);
                      setCopiedIdx(key);
                      window.setTimeout(() => setCopiedIdx(null), 1500);
                    }}
                    className="absolute top-2 right-2 px-2 py-1 rounded-md bg-white/15 hover:bg-white/25 text-white text-[10.5px] font-semibold inline-flex items-center gap-1"
                  >
                    {copiedIdx === key ? <Check className="w-3 h-3" /> : <Copy className="w-3 h-3" />}
                    {copiedIdx === key ? 'Đã chép' : 'Chép'}
                  </button>
                )}
              </div>
            );
          },
          a: ({ href, children }) => (
            <a href={href} target="_blank" rel="noopener noreferrer">
              {children}
            </a>
          ),
        }}
      >
        {content}
      </ReactMarkdown>
    </div>
  );
};

function extractText(node: React.ReactNode): string {
  if (typeof node === 'string') return node;
  if (typeof node === 'number') return String(node);
  if (Array.isArray(node)) return node.map(extractText).join('');
  if (React.isValidElement(node) && node.props) {
    return extractText((node.props as { children?: React.ReactNode }).children);
  }
  return '';
}
