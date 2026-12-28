import { PencilIcon, XIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Item } from '@/components/ui/item';
import type { MessageBox } from '../../core/chat/message-box.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { SentMessage } from '../message/SentMessage.tsx';

const locale = navigator.language;

/** The message that goes when the turn ends. */
export function QueuedMessage({ box, host, message, isAsking }: { box: MessageBox; host: HostConnection; message: string; isAsking: boolean }) {
  return (
    <Item variant="outline" size="xs" role="group" aria-label={copy.chatQueued(locale)} className="flex-nowrap items-start">
      <span className="text-muted-foreground">{copy.chatQueued(locale)}</span>
      <div className="max-h-24 min-w-0 flex-1 overflow-y-auto"><SentMessage host={host} message={message} /></div>
      <Button variant="outline" size="xs" title={copy.chatQueuedSendNowHelp(locale)} disabled={isAsking} onClick={() => void box.sendQueuedNow()}>{copy.chatQueuedSendNow(locale)}</Button>
      <Button variant="ghost" size="icon-xs" aria-label={copy.chatQueuedEdit(locale)} title={copy.chatQueuedEdit(locale)} onClick={box.editQueued}><PencilIcon /></Button>
      <Button variant="ghost" size="icon-xs" aria-label={copy.chatQueuedCancel(locale)} title={copy.chatQueuedCancel(locale)} onClick={box.dropQueued}><XIcon /></Button>
    </Item>
  );
}
