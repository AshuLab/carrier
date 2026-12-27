import { useMemo } from 'react';
import type { HostConnection } from '../../core/host/host.ts';
import { splitQuote } from '../../core/message/composing.ts';
import { sentMessage } from '../../core/message/sent.ts';
import { SentFiles, type OpenHere } from './SentFiles.tsx';

/** A message of the person: what it answers to, its words and its files. */
export function SentMessage({ host, message, openHere }: { host: HostConnection; message: string; openHere?: OpenHere }) {
  const { quote, text, files } = useMemo(() => {
    const { text: whole, files: sent } = sentMessage(message);
    const { quote: answered, rest } = splitQuote(whole);
    return { quote: answered, text: rest, files: sent };
  }, [message]);
  return (
    <div className="flex flex-col gap-2">
      {quote && <blockquote className="line-clamp-3 border-l-2 border-current/30 pl-2 opacity-70">{quote}</blockquote>}
      {text && <p className="text-(length:--chat-size) leading-(--chat-line) whitespace-pre-wrap">{text}</p>}
      {files.length > 0 && <SentFiles host={host} files={files} openHere={openHere} />}
    </div>
  );
}
