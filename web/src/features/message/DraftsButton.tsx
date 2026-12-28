import { InboxIcon, Trash2Icon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { PickLine } from '@/components/PickLine';
import { InputGroupButton } from '@/components/ui/input-group';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { Button } from '@/components/ui/button';
import { toast } from '@/components/ui/toast';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { AsideMessages } from '../../core/message/aside.ts';

const locale = navigator.language;
type Props = { aside: AsideMessages; box: Parameters<AsideMessages['put']>[0]; isEmpty: boolean; /** Where it is written, as the person knows it. */ origin: string; /** True when a dictation was going on, which the press only ends. */ endsDictation(): boolean };
const run = (action: Promise<void>) => void action.catch((error: Error) => toast.add({ type: 'error', title: error.message }));

/** The drafts of the message boxes, in one button: with something written it is put aside, and with nothing the ones there are show, to bring one back. */
export function DraftsButton({ aside, box, isEmpty, origin, endsDictation }: Props) {
  const { messages } = useSyncExternalStore(aside.subscribe, aside.state);
  const [isOpen, setOpen] = useState(false);
  const words = isEmpty && messages.length > 0 ? copy.chatDraftsTitle(locale) : copy.chatDraftSave(locale);
  const press = (next: boolean) => {
    if (next && endsDictation()) return;
    if (next && isEmpty === false) return run(aside.put(box, origin));
    setOpen(next);
  };
  const take = (id: string) => {
    setOpen(false);
    run(aside.take(id, box));
  };
  return (
    <Popover open={isOpen && messages.length > 0} onOpenChange={press}>
      <PopoverTrigger render={<InputGroupButton id="put-aside" size="icon-sm" className="relative" aria-label={messages.length > 0 ? `${words} (${messages.length})` : words} title={words} disabled={isEmpty && messages.length === 0} />}>
        <InboxIcon />
        {messages.length > 0 && <span aria-hidden className="absolute top-0.5 right-0.5 min-w-3.5 rounded-full bg-primary px-0.5 text-center text-[0.5625rem] leading-3.5 font-semibold text-primary-foreground tabular-nums">{messages.length}</span>}
      </PopoverTrigger>
      <PopoverContent align="end" className="max-h-80 w-80 gap-0 overflow-y-auto p-1">
        <p className="px-2 py-1 text-xs text-muted-foreground">{copy.chatDraftsTitle(locale)}</p>
        {messages.map(({ id, text, files, origin: from }) => (
          <div key={id} className="flex items-center gap-1">
            <PickLine stacked words={text || files.join(', ')} detail={from} pick={() => take(id)} />
            <Button variant="ghost" size="icon-xs" aria-label={copy.chatDraftDelete(locale)} title={copy.chatDraftDelete(locale)} onClick={() => run(aside.remove(id))}><Trash2Icon /></Button>
          </div>
        ))}
      </PopoverContent>
    </Popover>
  );
}
