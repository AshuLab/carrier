import { useMemo } from 'react';
import { Button } from '@/components/ui/button';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { splitQuote } from '../../../../src/client/message/composing.ts';
import { sentMessage } from '../../core/message/sent.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { goToQuote, SAID } from '../chat/go-to-quote.ts';
import { SentFiles, type OpenHere } from './SentFiles.tsx';
import { SentWords, type Named } from './SentWords.tsx';

const locale = navigator.language;

/** A message of the person: what it answers to, its words and its files. */
export function SentMessage({ host, message, named, openHere }: { host: HostConnection; message: string; /** What its words can name, once it is recorded. */ named?: Named; openHere?: OpenHere }) {
  const { quote, text, files } = useMemo(() => {
    const { text: whole, files: sent } = sentMessage(message);
    const { quote: answered, rest } = splitQuote(whole);
    return { quote: answered, text: rest, files: sent };
  }, [message]);
  return (
    <div className="flex flex-col gap-2">
      {quote && <Button variant="ghost" title={copy.chatReplyGoToQuote(locale)} aria-label={`${copy.chatReplyQuoted(locale)}: ${quote}`} className="h-auto justify-start rounded-l-none border-0 border-l-2 border-current/30 px-2 py-0.5 text-left font-normal whitespace-pre-wrap opacity-70 hover:opacity-100" onClick={({ currentTarget }) => goToQuote(currentTarget, quote)}><span className="line-clamp-3">{quote}</span></Button>}
      {text && <p {...{ [SAID]: '' }} className="text-(length:--chat-size) leading-(--chat-line) whitespace-pre-wrap"><SentWords text={text} named={named} /></p>}
      {files.length > 0 && <SentFiles host={host} files={files} openHere={openHere} />}
    </div>
  );
}
