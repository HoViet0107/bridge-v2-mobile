import React from 'react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import { Style3BView } from './Style3BView';

export const MarkdownView: React.FC<{
  content: string;
  onCopy?: (text: string) => void;
  className?: string;
  mode?: 'style3b' | 'plain';
}> = ({ content, onCopy, className = '', mode = 'style3b' }) => {
  if (!content) return null;

  if (mode === 'plain') {
    return (
      <div className={`bridge-md ${className}`}>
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
          {content}
        </ReactMarkdown>
      </div>
    );
  }

  return <Style3BView content={content} onCopy={onCopy} className={className} />;
};
