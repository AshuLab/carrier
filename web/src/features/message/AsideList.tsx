import { BookmarkIcon, Trash2Icon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { PickLine } from '@/components/PickLine';
import { InputGroupButton } from '@/components/ui/input-group';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { Button } from '@/components/ui/button';
import { toast } from '@/components/ui/toast';
import type { AsideMessages } from '../../core/message/aside.ts';

type Props = { aside: AsideMessages; box: Parameters<AsideMessages['put']>[0]; empty: boolean; origin: string };
const run = (action: Promise<void>) => void action.catch((error: Error) => toast.add({ type: 'error', title: error.message }));

/** Puts what is written aside, or brings back one that was. */
export function AsideList({ aside, box, empty, origin }: Props) {
  const { messages } = useSyncExternalStore(aside.subscribe, aside.state);
  if (empty === false) return <InputGroupButton size="icon-sm" aria-label="Put aside" title="Put aside" onClick={() => run(aside.put(box, origin))}><BookmarkIcon /></InputGroupButton>;
  if (messages.length === 0) return null;
  return (
    <Popover>
      <PopoverTrigger render={<InputGroupButton size="sm" title="Put aside" />}><BookmarkIcon />{messages.length}</PopoverTrigger>
      <PopoverContent className="max-h-80 w-80 gap-0 overflow-y-auto p-1">
        {messages.map(({ id, text, files, origin: from }) => (
          <div key={id} className="flex items-center gap-1">
            <PickLine stacked words={text || files.join(', ')} detail={from} pick={() => run(aside.take(id, box))} />
            <Button variant="ghost" size="icon-xs" aria-label="Delete" title="Delete" onClick={() => run(aside.remove(id))}><Trash2Icon /></Button>
          </div>
        ))}
      </PopoverContent>
    </Popover>
  );
}
