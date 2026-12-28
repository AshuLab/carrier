import { useMemo } from 'react';
import { chipLook } from '@/components/chip-look';
import { Button } from '@/components/ui/button';
import type { HostConnection } from '../../core/host/host.ts';
import { codeSpans } from '../../core/message/code-spans.ts';
import { splitQuote } from '../../core/message/composing.ts';
import { sentMessage } from '../../core/message/sent.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { goToQuote, SAID } from '../chat/go-to-quote.ts';
import { SentFiles, type OpenHere } from './SentFiles.tsx';

const locale = navigator.language;

/** A message of the person: what it answers to, its words and its files. */
export function SentMessage({ host, message, openHere }: { host: HostConnection; message: string; openHere?: OpenHere }) {
  const { quote, text, files } = useMemo(() => {
    const { text: whole, files: sent } = sentMessage(message);
    const { quote: answered, rest } = splitQuote(whole);
    return { quote: answered, text: rest, files: sent };
  }, [message]);
  return (
    <div className="flex flex-col gap-2">
      {quote && <Button variant="ghost" title={copy.chatReplyGoToQuote(locale)} aria-label={`${copy.chatReplyQuoted(locale)}: ${quote}`} className="h-auto justify-start rounded-l-none border-0 border-l-2 border-current/30 px-2 py-0.5 text-left font-normal whitespace-pre-wrap opacity-70 hover:opacity-100" onClick={({ currentTarget }) => goToQuote(currentTarget, quote)}><span className="line-clamp-3">{quote}</span></Button>}
      {text && <p {...{ [SAID]: '' }} className="text-(length:--chat-size) leading-(--chat-line) whitespace-pre-wrap">{codeSpans(text).map((part, at) => (part.code ? <code key={at} className={`font-mono ${chipLook}`}>{part.text}</code> : part.text))}</p>}
      {files.length > 0 && <SentFiles host={host} files={files} openHere={openHere} />}
    </div>
  );
}
