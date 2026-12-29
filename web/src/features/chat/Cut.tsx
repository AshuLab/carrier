import { useState, type ReactNode } from 'react';
import { ChevronDownIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Marker } from '@/components/ui/marker';
import { Separator } from '@/components/ui/separator';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { Code } from './Code.tsx';

const locale = navigator.language;
type Way = { icon: ReactNode; words: string; run(): void };
const Bar = () => <Separator orientation="vertical" className="h-3 bg-foreground/20 data-vertical:self-center" />;

/** A line across the conversation, and on it a capsule with whatever changed there; under it, quieter, what that means. */
export const CutLine = ({ detail, children }: { detail?: string; children: ReactNode }) => (
  <div className="flex flex-col gap-2 py-1.5">
    <Marker variant="separator" className="gap-3 before:mr-0 after:ml-0"><Badge variant="secondary" className="h-7 max-w-full min-w-0 shrink gap-2.5 px-3.5 text-xs font-semibold [&>svg]:size-3!">{children}</Badge></Marker>
    {detail && <p className="px-6 text-center text-[0.71875rem] text-pretty text-muted-foreground">{detail}</p>}
  </div>
);

/** Where the conversation was cut: what happened, what it came to and the way out. */
export function Cut({ icon, title, notes = [], detail, action, error }: { icon: ReactNode; title: string; notes?: (string | undefined)[]; detail?: string; action?: Way | false; /** What failed, as it was said; out of sight until it is asked for. */ error?: string }) {
  const [isOpen, setOpen] = useState(false);
  const [isPressed, setPressed] = useState(false);
  return (
    <>
      <CutLine detail={detail}>
        {icon}
        <span className={error === undefined ? undefined : 'text-destructive'}>{title}</span>
        {notes.map((note) => note && <span key={note} className="flex min-w-0 items-center gap-2.5 font-normal text-muted-foreground"><Bar /><span className="truncate">{note}</span></span>)}
        {action && <><Bar /><Button variant="link" size="xs" className="h-auto p-0 text-xs font-semibold" disabled={isPressed} onClick={() => (setPressed(true), action.run())}>{isPressed ? <Spinner /> : action.icon}{action.words}</Button></>}
        {error !== undefined && <><Bar /><Button variant="ghost" size="icon-xs" className="-mr-1.5 size-5" aria-expanded={isOpen} aria-label={copy.chatErrorDetails(locale)} title={copy.chatErrorDetails(locale)} onClick={() => setOpen(!isOpen)}><ChevronDownIcon className={isOpen ? 'rotate-180' : undefined} /></Button></>}
      </CutLine>
      {isOpen && error !== undefined && <Code value={error} language={copy.chatCodeOutput(locale)} />}
    </>
  );
}
