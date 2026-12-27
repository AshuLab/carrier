import { memo, useMemo, useRef, type MouseEvent } from 'react';
import ReactMarkdown, { defaultUrlTransform, type Components } from 'react-markdown';
import remarkGfm from 'remark-gfm';
import { CodeBlock, CodeBlockActions, CodeBlockCopyButton, CodeBlockLine } from '@/components/ui/code-block';
import { TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { CodeText } from '@/components/CodeText';
import { useHighlightedCode } from '@/hooks/use-highlighted-code';
import { CopiedTable } from './CopiedTable.tsx';
import { FILE, linkFiles } from './file-names.ts';

function Code({ value, language }: { value: string; language: string }) {
  const lines = useHighlightedCode(value, language);
  return (
    <CodeBlock>
      <CodeBlockActions><CodeBlockCopyButton value={value} /></CodeBlockActions>
      <CodeText>{lines.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText>
    </CodeBlock>
  );
}

const isWeb = (href: string) => /^https?:\/\//i.test(href);
const plain: Components = {
  pre: ({ children }) => <>{children}</>,
  code: ({ className, children, node }) => {
    const value = String(children);
    const language = /language-(\S+)/.exec(className ?? '')?.[1];
    const isBlock = language !== undefined || value.endsWith('\n') || node?.position?.start.line !== node?.position?.end.line;
    return isBlock ? <Code value={value.replace(/\n$/, '')} language={language ?? 'text'} /> : <code className="rounded bg-muted px-1 py-0.5 font-mono text-[0.9em]">{children}</code>;
  },
  // what an agent names is not asked for by the page: that would tell its address to whoever has it
  img: ({ src, alt }) => (typeof src === 'string' && isWeb(src) ? <a href={src} target="_blank" rel="noreferrer noopener">{alt || src}</a> : <>{alt}</>),
  thead: ({ children }) => <TableHeader>{children}</TableHeader>,
  tbody: ({ children }) => <TableBody>{children}</TableBody>,
  tr: ({ children }) => <TableRow>{children}</TableRow>,
  th: ({ children, style }) => <TableHead style={style}>{children}</TableHead>,
  td: ({ children, style }) => <TableCell className="whitespace-normal" style={style}>{children}</TableCell>,
};
const urlOf = (url: string) => (url.startsWith(FILE) ? url : defaultUrlTransform(url));

/** What an agent wrote, drawn as elements and never as HTML. `files` are the names in it that open something. */
export const Markdown = memo(function Markdown({ text, files = [], openFile }: { text: string; files?: string[]; openFile?(name: string, event: MouseEvent): void }) {
  const names = files.join('\n');
  const plugins = useMemo(() => [remarkGfm, linkFiles(names === '' ? [] : names.split('\n'))], [names]);
  const whole = useRef(text); // a new `components` for each piece of an answer would draw its tables again from nothing
  whole.current = text;
  const components = useMemo<Components>(() => ({
    ...plain,
    table: ({ children, node }) => <CopiedTable written={() => whole.current.slice(node?.position?.start.offset, node?.position?.end.offset)}>{children}</CopiedTable>,
    a: ({ href = '', children }) => {
      if (href.startsWith(FILE)) return <button type="button" className="cursor-pointer text-left underline underline-offset-3" onClick={(event) => openFile?.(decodeURIComponent(href.slice(FILE.length)), event)}>{children}</button>;
      return isWeb(href) ? <a className="underline underline-offset-3" href={href} target="_blank" rel="noreferrer noopener">{children}</a> : <>{children}</>;
    },
  }), [openFile]);
  return (
    <div className="flex min-w-0 flex-col gap-3 text-(length:--chat-size) leading-(--chat-line) wrap-break-word [&_blockquote]:border-l-2 [&_blockquote]:pl-3 [&_blockquote]:text-muted-foreground [&_h1]:text-lg [&_h1]:font-semibold [&_h2]:text-base [&_h2]:font-semibold [&_h3]:font-semibold [&_li]:my-1 [&_ol]:list-decimal [&_ol]:pl-6 [&_ul]:list-disc [&_ul]:pl-6 [&_ul:has(input)]:list-none [&_ul:has(input)]:pl-1">
      <ReactMarkdown remarkPlugins={plugins} components={components} urlTransform={urlOf}>{text}</ReactMarkdown>
    </div>
  );
});
