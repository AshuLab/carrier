import { useState } from 'react';
import { ReplyIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Message, MessageContent, MessageFooter, MessageHeader } from '@/components/ui/message';
import type { Row } from '../../core/chat/feed/rows.ts';
import { footerParts } from '../../core/chat/look.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { sentAs, sentMessage } from '../../core/message/sent.ts';
import { SentMessage } from '../message/SentMessage.tsx';
import type { OpenHere } from '../message/SentFiles.tsx';
import type { ItemActions } from './FeedItem.tsx';
import type { Named } from '../message/SentWords.tsx';
import { Ago, CopyTool, MessageTool, useCopied } from './MessageTools.tsx';
import { PersonBubble } from './PersonMessage.tsx';

const locale = navigator.language;
type Props = { row: Row<'user'>; host: HostConnection; chosen: Preferences; openHere?: OpenHere; quote?(words: string): void; named: Omit<Named, 'references'> } & Pick<ItemActions, 'elsewhere' | 'titleThere'>;

/** Whose message it is, when another session sent it; one of a host this client does not have cannot be opened. */
function SentFrom({ from, elsewhere, titleThere, openSession }: { from: NonNullable<Row<'user'>['event']['from']>; openSession: Named['openSession'] } & Pick<ItemActions, 'elsewhere' | 'titleThere'>) {
  const { sessionId, serverId, title } = from;
  if (serverId === undefined) return <Button variant="link" size="xs" onClick={() => openSession(sessionId)}>{copy.chatReferenceSentFrom(locale, { title })}</Button>;
  const host = elsewhere(serverId);
  if (host === undefined) return copy.chatReferenceSentFromElsewhere(locale);
  const there = titleThere(serverId, sessionId);
  return <Button variant="link" size="xs" onClick={() => host.open(sessionId)}>{there === undefined ? copy.chatReferenceSentFromSessionOn(locale, { host: host.name }) : copy.chatReferenceSentFromHost(locale, { title: there, host: host.name })}</Button>;
}

/** What the person said, and under it, when it is pointed at, when it was sent and what can be done with it. */
export function PersonRow({ row: { event }, host, chosen, openHere, quote, named, elsewhere, titleThere }: Props) {
  const [isPointed, setPointed] = useState(false);
  const copied = useCopied();
  const message = sentAs(event);
  const parts = footerParts({ pointed: isPointed || copied.isCopied, last: false }, chosen);
  return (
    <Message align="end" onPointerEnter={() => setPointed(true)} onPointerLeave={() => setPointed(false)}>
      <MessageContent>
        {event.from && <MessageHeader><SentFrom from={event.from} openSession={named.openSession} {...{ elsewhere, titleThere }} /></MessageHeader>}
        <PersonBubble><SentMessage host={host} openHere={openHere} message={message} named={{ ...named, references: event.references ?? [] }} /></PersonBubble>
        <MessageFooter className={`h-6 justify-end gap-3 px-0 focus-within:opacity-100 ${parts ? '' : 'opacity-0'}`}>
          {parts?.time && <Ago at={event.at} chosen={chosen} />}
          {quote && <MessageTool words={copy.chatReplyToMessage(locale)} onClick={() => quote(sentMessage(event.text).text)}><ReplyIcon /></MessageTool>}
          <CopyTool copied={copied} text={message} />
        </MessageFooter>
      </MessageContent>
    </Message>
  );
}
