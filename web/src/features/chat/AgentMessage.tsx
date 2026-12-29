import { GitBranchIcon, ReplyIcon } from '@/components/icons';
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { Badge } from '@/components/ui/badge';
import { Message, MessageContent, MessageFooter } from '@/components/ui/message';
import type { Row, TurnSummary } from '../../core/chat/feed/rows.ts';
import { footerParts } from '../../core/chat/look.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { FileExplorer } from '../../core/files/explorer.ts';
import { jsonMessage } from '../../core/chat/json-message.ts';
import { linkAction, type FileLinks } from '../../core/files/links.ts';
import { fileMentions } from '../../core/files/mentions.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { modelWords } from '../fleet/epic/timeline-agents.ts';
import type { OpenHere } from '../message/SentFiles.tsx';
import { durationWords, tokenWords } from './figures.ts';
import { JsonReport } from './JsonReport.tsx';
import { Markdown } from './Markdown.tsx';
import { Ago, CopyTool, MessageTool, useCopied } from './MessageTools.tsx';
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

/** What the agent said, and under it what can be done with it and what its turn took. */
export function AgentMessage({ row, turn, isLast, chosen, quote, fork, links, files, folder, openHere }: Props) {
  const { text, writing } = row;
  const names = useMemo(() => (writing ? [] : fileMentions(text)), [text, writing]);
  const report = useMemo(() => (writing ? undefined : jsonMessage(text)), [text, writing]);
  const said = useRef<HTMLDivElement>(null);
  const { found } = useSyncExternalStore(links.subscribe, links.state);
  const [isPointed, setPointed] = useState(false);
  const copied = useCopied();
  useEffect(() => links.ask(names), [links, names]);
  const open = useMemo(() => (name: string, { metaKey, ctrlKey, altKey }: { metaKey: boolean; ctrlKey: boolean; altKey: boolean }) => {
    const link = links.state().found[name];
    const action = link && linkAction(link, folder, { mod: metaKey || ctrlKey, alt: altKey });
    if (action?.do === 'reveal') void files.reveal(action.path, { line: action.line, folder: action.isFolder });
    else if (action) openHere(action);
  }, [links, files, folder, openHere]);
  const linked = useMemo(() => names.filter((name) => found[name] && linkAction(found[name], folder)), [names, found, folder]);
  const parts = footerParts({ pointed: isPointed || copied.isCopied, last: isLast }, chosen);
  const details = turn && parts ? [
    parts.duration && turn.summary.ms !== undefined && durationWords(turn.summary.ms), ...numbersOf(turn.summary, parts.numbers),
  ].filter(Boolean).join(' · ') : '';
  return (
    <Message onPointerEnter={() => setPointed(true)} onPointerLeave={() => setPointed(false)}>
      <MessageContent>
        <div ref={said} {...{ [SAID]: '' }}>{report ? <JsonReport message={report} /> : <Markdown text={text} files={linked} openFile={open} />}</div>
        {writing === false && (
          <MessageFooter className={`h-6 gap-3 px-0 focus-within:opacity-100 ${parts ? '' : 'opacity-0'}`}>
            <CopyTool copied={copied} text={text} plain={() => said.current!.innerText} />
            {quote && <MessageTool words={copy.chatReplyToMessage(locale)} onClick={() => quote(said.current!.innerText)}><ReplyIcon /></MessageTool>}
            {fork && <MessageTool words={copy.chatForkFromHere(locale)} onClick={fork}><GitBranchIcon /></MessageTool>}
            {parts?.time && turn?.at !== undefined && <Ago at={turn.at} chosen={chosen} />}
            {parts && turn?.summary.model && <Badge variant="secondary" className="h-4.5 text-[0.6875rem]" title={turn.summary.model}>{modelWords(turn.summary.model)}</Badge>}
            <span className="truncate font-normal tabular-nums" title={turn && breakdown(turn.summary)}>{details}</span>
          </MessageFooter>
        )}
      </MessageContent>
    </Message>
  );
}
