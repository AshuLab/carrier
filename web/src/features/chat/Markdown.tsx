import { memo, useMemo, useRef, type ComponentProps, type MouseEvent } from 'react';
import ReactMarkdown, { defaultUrlTransform, type Components } from 'react-markdown';
import rehypeKatex from 'rehype-katex';
import remarkGfm from 'remark-gfm';
import remarkMath from 'remark-math';
import { TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { FoldCard } from '@/components/FoldCard';
import { textParts } from '../../core/chat/text-parts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { isAlert, markAlerts, type AlertKind } from './alerts.ts';
import { Code } from './Code.tsx';
import { CopiedTable } from './CopiedTable.tsx';
import { Diagram } from './Diagram.tsx';
import { FILE, linkFiles } from './file-names.ts';

const isWeb = (href: string) => /^https?:\/\//i.test(href);
const locale = navigator.language;
const alerts: Record<AlertKind, { words: string; look: string }> = {
  note: { words: copy.chatAlertNote(locale), look: 'border-blue-500 bg-blue-500/10 *:first:text-blue-600 dark:*:first:text-blue-400' }, tip: { words: copy.chatAlertTip(locale), look: 'border-green-500 bg-green-500/10 *:first:text-green-700 dark:*:first:text-green-400' },
  important: { words: copy.chatAlertImportant(locale), look: 'border-purple-500 bg-purple-500/10 *:first:text-purple-600 dark:*:first:text-purple-400' }, warning: { words: copy.chatAlertWarning(locale), look: 'border-orange-500 bg-orange-500/10 *:first:text-orange-700 dark:*:first:text-orange-400' },
  caution: { words: copy.chatAlertCaution(locale), look: 'border-red-500 bg-red-500/10 *:first:text-red-600 dark:*:first:text-red-400' },
};
const plain: Components = {
  blockquote: ({ children, node }) => {
    const kind = node?.properties['data-alert'] ?? node?.properties.dataAlert;
    if (isAlert(kind) === false) return <blockquote className="border-l-2 pl-3 text-muted-foreground">{children}</blockquote>;
    return <div role="note" className={`flex flex-col gap-1 rounded-lg border-l-3 px-3 py-2 ${alerts[kind].look}`}><p className="text-xs font-semibold">{alerts[kind].words}</p>{children}</div>;
  },
  pre: ({ children }) => <>{children}</>,
  code: ({ className, children, node }) => {
    const value = String(children);
    const language = /language-(\S+)/.exec(className ?? '')?.[1];
    const isBlock = language !== undefined || value.endsWith('\n') || node?.position?.start.line !== node?.position?.end.line;
    if (language === 'mermaid') return <Diagram source={value.trim()} />;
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

// MathML, which the browser draws by itself: with no styles nor fonts of its own
type Plugins = ComponentProps<typeof ReactMarkdown>;
const formulas: Plugins['rehypePlugins'] = [[rehypeKatex, { output: 'mathml', throwOnError: false }]];

type Written = { text: string; files?: string[]; openFile?(name: string, event: MouseEvent): void };

/** What an agent wrote, drawn as elements and never as HTML. `files` are the names in it that open something. */
export const Markdown = memo(function Markdown({ text, files = [], openFile }: Written) {
  return (
    <div className="flex min-w-0 flex-col gap-3 text-(length:--chat-size) leading-(--chat-line) wrap-break-word [&_h1]:text-lg [&_h1]:font-semibold [&_h2]:text-base [&_h2]:font-semibold [&_h3]:font-semibold [&_li]:my-1 [&_ol]:list-decimal [&_ol]:pl-6 [&_ul]:list-disc [&_ul]:pl-6 [&_ul:has(input)]:list-none [&_ul:has(input)]:pl-1">
      {textParts(text).map((part, at) => {
        const inside = { text: part.text, files, openFile };
        return part.is === 'text' ? <Part key={at} {...inside} /> : <FoldCard key={at} title={part.summary || copy.chatDetails(locale)} startsOpen={part.isOpen}><Markdown {...inside} /></FoldCard>;
      })}
    </div>
  );
});

function Part({ text, files = [], openFile }: Written) {
  const names = files.join('\n');
  const plugins = useMemo<Plugins['remarkPlugins']>(() => [remarkGfm, [remarkMath, { singleDollarTextMath: false }], markAlerts, linkFiles(names === '' ? [] : names.split('\n'))], [names]);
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
  return <ReactMarkdown remarkPlugins={plugins} rehypePlugins={formulas} components={components} urlTransform={urlOf}>{text}</ReactMarkdown>;
}
