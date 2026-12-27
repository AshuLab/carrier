import { useEffect, useState } from 'react';
import { CopyIcon, EllipsisIcon, MessageSquarePlusIcon, ReplyIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { ButtonGroup } from '@/components/ui/button-group';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSub, DropdownMenuSubContent, DropdownMenuSubTrigger, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;
/** On an agent's text, so that what is selected in it can be answered. */
export const SAID = 'data-said';
type Selected = { words: string; x: number; y: number; isBelow: boolean };
type Props = { reply?(words: string, agent?: string): void; /** The agents that can take the words here. */ agents: string[]; askApart?(words: string): void };

function selected(): Selected | undefined {
  const selection = document.getSelection();
  if (selection === null || selection.isCollapsed || selection.rangeCount === 0) return undefined;
  const textOf = (node: Node | null) => (node instanceof Element ? node : node?.parentElement)?.closest(`[${SAID}]`);
  const words = selection.toString().trim();
  if (words === '' || textOf(selection.anchorNode) == null || textOf(selection.anchorNode) !== textOf(selection.focusNode)) return undefined;
  const { left, width, top, bottom } = selection.getRangeAt(0).getBoundingClientRect();
  const isBelow = top < 100;
  return { words, x: Math.min(innerWidth - 130, Math.max(130, left + width / 2)), y: isBelow ? bottom + 8 : top - 8, isBelow };
}

/** What can be done with the words selected in an agent's text, over them. */
export function SelectionPill({ reply, agents, askApart }: Props) {
  const [shown, setShown] = useState<Selected>();
  useEffect(() => {
    const isMine = (event: Event) => event.target instanceof Element && event.target.closest('[data-pill]') !== null;
    const ended = (event: Event) => isMine(event) || setTimeout(() => setShown(selected())); // the click that ends a selection lets go of it after
    const away = (event: Event) => isMine(event) || setShown(undefined);
    const typed = (event: KeyboardEvent) => isMine(event) || ['Shift', 'Meta', 'Control', 'Alt'].includes(event.key) || setShown(undefined);
    const extended = (event: KeyboardEvent) => event.shiftKey && event.key.startsWith('Arrow') && setShown(selected());
    addEventListener('pointerup', ended);
    addEventListener('pointerdown', away);
    addEventListener('keydown', typed);
    addEventListener('keyup', extended);
    addEventListener('scroll', away, true);
    return () => {
      removeEventListener('pointerup', ended);
      removeEventListener('pointerdown', away);
      removeEventListener('keydown', typed);
      removeEventListener('keyup', extended);
      removeEventListener('scroll', away, true);
    };
  }, []);
  if (shown === undefined) return null;
  const { words, x, y, isBelow } = shown;
  const done = (does: () => void) => () => {
    does();
    document.getSelection()?.removeAllRanges();
    setShown(undefined);
  };
  return (
    <div data-pill className={`fixed z-40 -translate-x-1/2 rounded-lg bg-popover shadow-md ${isBelow ? '' : '-translate-y-full'}`} style={{ left: x, top: y }} onPointerDown={(event) => event.preventDefault()}>
      <ButtonGroup>
        {reply && <Button variant="outline" size="sm" onClick={done(() => reply(words))}><ReplyIcon />{copy.chatReply(locale)}</Button>}
        <Button variant="outline" size="sm" onClick={done(() => void navigator.clipboard.writeText(words))}><CopyIcon />{copy.chatCopy(locale)}</Button>
        {(askApart || reply) && (
          <DropdownMenu>
            <DropdownMenuTrigger render={<Button variant="outline" size="icon-sm" aria-label={copy.chatReplyMore(locale)} title={copy.chatReplyMore(locale)} />}><EllipsisIcon /></DropdownMenuTrigger>
            <DropdownMenuContent data-pill align="end" className="w-56">
              {askApart && <DropdownMenuItem onClick={done(() => askApart(words))}><MessageSquarePlusIcon />{copy.chatReplyNewSession(locale)}</DropdownMenuItem>}
              {reply && (agents.length === 0 ? <DropdownMenuItem disabled>{copy.chatReplyNoAgent(locale)}</DropdownMenuItem> : (
                <DropdownMenuSub>
                  <DropdownMenuSubTrigger>{copy.chatReplyAskAgent(locale)}</DropdownMenuSubTrigger>
                  <DropdownMenuSubContent data-pill>{agents.map((agent) => <DropdownMenuItem key={agent} onClick={done(() => reply(words, agent))}>{agent}</DropdownMenuItem>)}</DropdownMenuSubContent>
                </DropdownMenuSub>
              ))}
            </DropdownMenuContent>
          </DropdownMenu>
        )}
      </ButtonGroup>
    </div>
  );
}
