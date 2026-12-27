import { CheckIcon, CopyIcon, GitForkIcon, ReplyIcon } from '@/components/icons';
import { useEffect, useMemo, useState, useSyncExternalStore, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Message, MessageContent, MessageFooter } from '@/components/ui/message';
import type { Row, TurnSummary } from '../../core/chat/feed/rows.ts';
import { footerParts } from '../../core/chat/look.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { FileExplorer } from '../../core/files/explorer.ts';
import { linkAction, type FileLinks, type LinkAction } from '../../core/files/links.ts';
import { fileMentions } from '../../core/files/mentions.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { clockWords } from '../../core/preferences/time.ts';
import { durationWords, tokenWords } from './figures.ts';
import { Markdown } from './Markdown.tsx';

const locale = navigator.language;
export type OpenHere = (action: Extract<LinkAction, { do: 'open' | 'show' }>) => void;
export type FilesOfMessage = { links: FileLinks; files: FileExplorer; /** The session's, when its files are on this machine. */ folder?: string; openHere: OpenHere };
type Props = FilesOfMessage & { row: Row<'agent'>; /** The end of its turn, when this is what the turn ended with. */ turn?: { summary: TurnSummary; at?: number }; isLast: boolean; chosen: Preferences; quote?(): void; fork?(): void };

function numbersOf({ input = 0, cacheRead = 0, cacheWrite = 0, output, context }: TurnSummary, which: Preferences['chat.footerNumbers']) {
  const read = input + cacheRead + cacheWrite;
  if (which === 'none') return [];
  if (which === 'read') return read > 0 ? [copy.chatContextIn(locale, { count: tokenWords(read) })] : [];
  return [(context ?? read) > 0 && copy.chatContextTokens(locale, { count: tokenWords(context ?? read) }), output !== undefined && copy.chatTokensOut(locale, { count: tokenWords(output) })].filter((one) => one !== false);
}

function Action({ words, onClick, children }: { words: string; onClick(): void; children: ReactNode }) {
  return <Button variant="ghost" size="icon-xs" aria-label={words} title={words} onClick={onClick}>{children}</Button>;
}

/** What the agent said, and under it what can be done with it and what its turn took. */
export function AgentMessage({ row, turn, isLast, chosen, quote, fork, links, files, folder, openHere }: Props) {
  const { text, writing } = row;
  const names = useMemo(() => (writing ? [] : fileMentions(text)), [text, writing]);
  const { found } = useSyncExternalStore(links.subscribe, links.state);
  const [isPointed, setPointed] = useState(false);
  const [isCopied, setCopied] = useState(false);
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
    parts.time && turn.at !== undefined && clockWords(turn.at, chosen, locale), turn.summary.model,
    parts.duration && turn.summary.ms !== undefined && durationWords(turn.summary.ms), ...numbersOf(turn.summary, parts.numbers),
  ].filter(Boolean).join(' · ') : '';
  return (
    <Message onPointerEnter={() => setPointed(true)} onPointerLeave={() => setPointed(false)}>
      <MessageContent>
        <Markdown text={text} files={linked} openFile={open} />
        {writing === false && (
          <MessageFooter className={`h-6 gap-1 px-0 focus-within:opacity-100 ${parts ? '' : 'opacity-0'}`}>
            <Action words={isCopied ? copy.chatCopied(locale) : copy.chatCopyMessage(locale)} onClick={() => void navigator.clipboard.writeText(text).then(() => setCopied(true))}>{isCopied ? <CheckIcon /> : <CopyIcon />}</Action>
            {quote && <Action words={copy.chatReplyToMessage(locale)} onClick={quote}><ReplyIcon /></Action>}
            {fork && <Action words={copy.chatForkFromHere(locale)} onClick={fork}><GitForkIcon /></Action>}
            <span className="truncate pl-1 font-normal tabular-nums">{details}</span>
          </MessageFooter>
        )}
      </MessageContent>
    </Message>
  );
}
