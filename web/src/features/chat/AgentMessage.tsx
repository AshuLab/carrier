import { CheckIcon, CopyIcon, GitBranchIcon, ReplyIcon } from '@/components/icons';
import { useEffect, useMemo, useRef, useState, useSyncExternalStore, type ReactNode } from 'react';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { Message, MessageContent, MessageFooter } from '@/components/ui/message';
import type { Row, TurnSummary } from '../../core/chat/feed/rows.ts';
import { footerParts } from '../../core/chat/look.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { FileExplorer } from '../../core/files/explorer.ts';
import { jsonMessage } from '../../core/chat/json-message.ts';
import { linkAction, type FileLinks } from '../../core/files/links.ts';
import { fileMentions } from '../../core/files/mentions.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { timeAgoWords } from '../../core/preferences/time.ts';
import { useNow } from '@/hooks/use-now';
import { modelWords } from '../fleet/epic/timeline-agents.ts';
import type { OpenHere } from '../message/SentFiles.tsx';
import { durationWords, tokenWords } from './figures.ts';
import { JsonReport } from './JsonReport.tsx';
import { Markdown } from './Markdown.tsx';
import { SAID } from './go-to-quote.ts';

const locale = navigator.language;
export type FilesOfMessage = { links: FileLinks; files: FileExplorer; /** The session's, when its files are on this machine. */ folder?: string; openHere: OpenHere };
type Props = FilesOfMessage & { row: Row<'agent'>; /** The end of its turn, when this is what the turn ended with. */ turn?: { summary: TurnSummary; at?: number }; isLast: boolean; chosen: Preferences; quote?(words: string): void; fork?(): void };

function numbersOf({ input = 0, cacheRead = 0, cacheWrite = 0, output, context }: TurnSummary, which: Preferences['chat.footerNumbers']) {
  const read = input + cacheRead + cacheWrite;
  if (which === 'none') return [];
  if (which === 'read') return read > 0 ? [copy.chatContextIn(locale, { count: tokenWords(read) })] : [];
  return [(context ?? read) > 0 && copy.chatContextTokens(locale, { count: tokenWords(context ?? read) }), output !== undefined && copy.chatTokensOut(locale, { count: tokenWords(output) })].filter((one) => one !== false);
}

/** Each count of the turn, for who stops over the line. */
function breakdown({ context, input, cacheRead, cacheWrite, output }: TurnSummary): string {
  const counts = [input !== undefined && copy.chatBreakdownInput(locale, { count: input }), cacheRead !== undefined && copy.chatBreakdownCacheRead(locale, { count: cacheRead }), cacheWrite !== undefined && copy.chatBreakdownCacheWrite(locale, { count: cacheWrite }), output !== undefined && copy.chatBreakdownOutput(locale, { count: output })].filter((one) => one !== false);
  return [context !== undefined && copy.chatBreakdownContext(locale, { count: context }), counts.length > 0 && copy.chatBreakdownCalls(locale), ...counts].filter(Boolean).join('\n');
}
const control = 'text-muted-foreground [&_svg]:size-3.5!';
function Action({ words, onClick, children }: { words: string; onClick(): void; children: ReactNode }) {
  return <Button variant="ghost" size="icon-xs" className={control} aria-label={words} title={words} onClick={onClick}>{children}</Button>;
}

const HOUR = 3_600_000;
/** It counts while a minute more is seen. */
const Ago = ({ at, chosen }: { at: number; chosen: Preferences }) => timeAgoWords(at, useNow(Date.now() - at < HOUR), chosen, locale);

/** What the agent said, and under it what can be done with it and what its turn took. */
export function AgentMessage({ row, turn, isLast, chosen, quote, fork, links, files, folder, openHere }: Props) {
  const { text, writing } = row;
  const names = useMemo(() => (writing ? [] : fileMentions(text)), [text, writing]);
  const report = useMemo(() => (writing ? undefined : jsonMessage(text)), [text, writing]);
  const said = useRef<HTMLDivElement>(null);
  const { found } = useSyncExternalStore(links.subscribe, links.state);
  const [isPointed, setPointed] = useState(false);
  const [isCopied, setCopied] = useState(false);
  const copyWords = isCopied ? copy.chatCopied(locale) : copy.chatCopyMessage(locale);
  const copyAs = (words: string) => void navigator.clipboard.writeText(words).then(() => setCopied(true));
  useEffect(() => links.ask(names), [links, names]);
  useEffect(() => {
    if (isCopied === false) return;
    const timer = setTimeout(() => setCopied(false), 2000);
    return () => clearTimeout(timer);
  }, [isCopied]);
  const open = useMemo(() => (name: string, { metaKey, ctrlKey, altKey }: { metaKey: boolean; ctrlKey: boolean; altKey: boolean }) => {
    const link = links.state().found[name];
    const action = link && linkAction(link, folder, { mod: metaKey || ctrlKey, alt: altKey });
    if (action?.do === 'reveal') void files.reveal(action.path, { line: action.line, folder: action.isFolder });
    else if (action) openHere(action);
  }, [links, files, folder, openHere]);
  const linked = useMemo(() => names.filter((name) => found[name] && linkAction(found[name], folder)), [names, found, folder]);
  const parts = footerParts({ pointed: isPointed || isCopied, last: isLast }, chosen);
  const details = turn && parts ? [
    parts.duration && turn.summary.ms !== undefined && durationWords(turn.summary.ms), ...numbersOf(turn.summary, parts.numbers),
  ].filter(Boolean).join(' · ') : '';
  return (
    <Message onPointerEnter={() => setPointed(true)} onPointerLeave={() => setPointed(false)}>
      <MessageContent>
        <div ref={said} {...{ [SAID]: '' }}>{report ? <JsonReport message={report} /> : <Markdown text={text} files={linked} openFile={open} />}</div>
        {writing === false && (
          <MessageFooter className={`h-6 gap-3 px-0 focus-within:opacity-100 ${parts ? '' : 'opacity-0'}`}>
            <DropdownMenu>
              <DropdownMenuTrigger render={<Button variant="ghost" size="icon-xs" className={control} aria-label={copyWords} title={copyWords} />}>{isCopied ? <CheckIcon className="text-green-600 dark:text-green-400" /> : <CopyIcon />}</DropdownMenuTrigger>
              <DropdownMenuContent className="w-44">
                <DropdownMenuItem onClick={() => copyAs(text)}>{copy.chatCopyAsMarkdown(locale)}</DropdownMenuItem>
                <DropdownMenuItem onClick={() => copyAs(said.current!.innerText)}>{copy.chatCopyAsPlainText(locale)}</DropdownMenuItem>
              </DropdownMenuContent>
            </DropdownMenu>
            {quote && <Action words={copy.chatReplyToMessage(locale)} onClick={() => quote(said.current!.innerText)}><ReplyIcon /></Action>}
            {fork && <Action words={copy.chatForkFromHere(locale)} onClick={fork}><GitBranchIcon /></Action>}
            {parts?.time && turn?.at !== undefined && <span className="shrink-0 font-normal"><Ago at={turn.at} chosen={chosen} /></span>}
            {parts && turn?.summary.model && <Badge variant="secondary" className="h-4.5 text-[0.6875rem]" title={turn.summary.model}>{modelWords(turn.summary.model)}</Badge>}
            <span className="truncate font-normal tabular-nums" title={turn && breakdown(turn.summary)}>{details}</span>
          </MessageFooter>
        )}
      </MessageContent>
    </Message>
  );
}
