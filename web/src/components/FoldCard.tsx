import { cn } from 'cn';
import { CheckIcon, ChevronRightIcon, XIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { Spinner } from '@/components/ui/spinner';

export type FoldStatus = 'running' | 'done' | 'failed';
const marks: Record<FoldStatus, ReactNode> = { running: <Spinner />, done: <CheckIcon />, failed: <XIcon /> };

/** The line of every card and of every row inside one, always in this order. */
type Line = {
  status?: FoldStatus;
  /** In place of the mark of `status`. */
  icon?: ReactNode;
  title: ReactNode;
  /** Beside the title: what kind of thing it is. */
  accessory?: ReactNode;
  /** How much it was: "8 steps". */
  summary?: ReactNode;
  /** What went wrong in it: "1 failed". */
  alert?: ReactNode;
  /** At the right: how long it took, or what it gave. */
  time?: ReactNode;
};
type Folds = { /** What is inside; with nothing yet, it does not open. */ children?: ReactNode; open?: boolean; setOpen?(open: boolean): void; startsOpen?: boolean };

function Words({ status, icon, title, accessory, summary, alert, time }: Line) {
  return (
    <>
      {(icon ?? status) && <span aria-hidden={status !== 'running'} className={cn('flex size-4 shrink-0 items-center justify-center text-muted-foreground [&_svg]:size-4', status === 'failed' && 'text-destructive')}>{status === 'running' ? marks.running : (icon ?? marks[status!])}</span>}
      <span className={cn('min-w-0 truncate', status === 'running' && 'shimmer motion-reduce:shimmer-none', status === 'failed' && 'text-destructive')}>{title}</span>
      {accessory && <span className="flex shrink-0 items-center gap-1 text-muted-foreground [&_svg]:size-3.5">{accessory}</span>}
      {summary && <span className="shrink-0 text-xs text-muted-foreground">{summary}</span>}
      <span className="ml-auto flex shrink-0 items-center gap-2 pl-2 text-xs text-muted-foreground tabular-nums">{alert && <span className="text-destructive">{alert}</span>}{time}</span>
    </>
  );
}
const Chevron = ({ isHidden }: { isHidden?: boolean }) => <ChevronRightIcon aria-hidden className={cn('size-4 shrink-0 text-muted-foreground transition-transform group-aria-expanded/fold:rotate-90', isHidden && 'invisible')} />;
const pressed = 'group/fold flex min-w-0 flex-1 items-center gap-2 text-left outline-none focus-visible:ring-3 focus-visible:ring-ring/50';
const unfold = 'h-(--collapsible-panel-height) overflow-hidden transition-[height] duration-200 motion-reduce:transition-none data-ending-style:h-0 data-starting-style:h-0';

/** One line that folds what is under it: a run of steps, a delegation, a preparation, an execution. */
export function FoldCard({ children, open, setOpen, startsOpen, go, action, footer, label, ...line }: Line & Folds & { /** It opens a screen and folds nothing. */ go?(): void; /** A button of its own, at the end of the line. */ action?: ReactNode; /** Under the line, also while it is folded. */ footer?: ReactNode; /** What a reader hears of the line, when its words are not enough. */ label?: string }) {
  const face = <><Words {...line} /><Chevron isHidden={go === undefined && !children} /></>;
  const shape = cn(pressed, 'min-h-9 rounded-lg px-3 py-1.5', (go || children) && 'cursor-pointer hover:bg-muted/50');
  return (
    <Collapsible open={open} defaultOpen={startsOpen} onOpenChange={setOpen} className="w-full min-w-0 rounded-lg border bg-card text-sm text-card-foreground">
      <div className="flex items-center">
        {go ? <Button variant="ghost" aria-label={label} className={cn(shape, 'h-auto shrink justify-start font-normal')} onClick={go}>{face}</Button> : children ? <CollapsibleTrigger aria-label={label} className={shape}>{face}</CollapsibleTrigger> : <div className={shape}>{face}</div>}
        {action && <span className="flex shrink-0 items-center gap-1 pr-2">{action}</span>}
      </div>
      {children && <CollapsibleContent className={unfold}><div className="flex flex-col gap-1 border-t px-3 py-2">{children}</div></CollapsibleContent>}
      {footer && <div className="border-t px-3 py-2">{footer}</div>}
    </Collapsible>
  );
}

/** A line inside a `FoldCard`: one step, that can open too. */
export function FoldRow({ children, open, setOpen, startsOpen, ...line }: Line & Folds) {
  const shape = cn(pressed, 'min-h-7 w-full rounded-md px-1');
  if (!children) return <div className={shape}><Words {...line} /></div>;
  return (
    <Collapsible open={open} defaultOpen={startsOpen} onOpenChange={setOpen} className="min-w-0">
      <CollapsibleTrigger className={cn(shape, 'cursor-pointer hover:bg-muted/50')}><Words {...line} /><Chevron /></CollapsibleTrigger>
      <CollapsibleContent className={unfold}><div className="py-1 pl-7">{children}</div></CollapsibleContent>
    </Collapsible>
  );
}
