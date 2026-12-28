import { cn } from 'cn';
import { CheckIcon, ChevronRightIcon, SquareIcon, TriangleAlertIcon, XIcon } from '@/components/icons';
import { useEffect, useState, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { Spinner } from '@/components/ui/spinner';
import { GlowEdge, type Glow } from './GlowEdge.tsx';
import { StepNode } from './StepNode.tsx';

export type FoldStatus = 'running' | 'done' | 'failed' | 'stopped';
const TICK_MS = 1400;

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

/** What ended well says so for a moment and gives its place back: at rest a line has no mark. */
function useTick(status?: FoldStatus): boolean {
  const [was, setWas] = useState(status);
  const [isFresh, setFresh] = useState(false);
  if (was !== status) {
    setWas(status);
    setFresh(was === 'running' && status === 'done');
  }
  useEffect(() => {
    if (isFresh === false) return;
    const timer = setTimeout(() => setFresh(false), TICK_MS);
    return () => clearTimeout(timer);
  }, [isFresh]);
  return isFresh;
}

function CardMark({ status, icon }: Pick<Line, 'status' | 'icon'>) {
  const isFresh = useTick(status);
  const marks: Record<FoldStatus, ReactNode> = {
    running: <Spinner className="size-3.5" />, failed: <TriangleAlertIcon className="text-destructive" />, stopped: icon ?? <SquareIcon className="size-2.5 fill-current" />,
    done: isFresh ? <CheckIcon className="text-green-600 motion-safe:animate-in motion-safe:zoom-in-50 dark:text-green-400" /> : icon,
  };
  const mark = status ? marks[status] : icon;
  return mark && <span aria-hidden={status !== 'running'} className="flex size-4 shrink-0 items-center justify-center text-muted-foreground [&_svg:not([class*='size-'])]:size-3.5">{mark}</span>;
}

function RowMark({ status, icon }: Pick<Line, 'status' | 'icon'>) {
  const marks: Record<FoldStatus, ReactNode> = { running: <Spinner />, done: icon ?? <CheckIcon />, failed: icon ?? <XIcon />, stopped: icon ?? <SquareIcon /> };
  const mark = status ? marks[status] : icon;
  return mark && <StepNode tone={status === 'failed' ? 'failed' : undefined}>{mark}</StepNode>;
}

const Words = ({ status, title, accessory, summary, alert, time }: Omit<Line, 'icon'>) => (
  <>
    <span className={cn('min-w-0 truncate', status === 'running' && 'text-muted-foreground shimmer motion-reduce:shimmer-none', status === 'failed' && 'text-destructive')}>{title}</span>
    {accessory && <span className="flex shrink-0 items-center gap-1 text-muted-foreground [&_svg]:size-3.5">{accessory}</span>}
    {summary && <span className="shrink-0 text-muted-foreground">{summary}</span>}
    {alert && <span className="shrink-0 text-destructive">{alert}</span>}
    <span className="ml-auto flex shrink-0 items-center gap-2 pl-2 text-xs text-muted-foreground/70 tabular-nums">{time}</span>
  </>
);
const Chevron = ({ isHidden }: { isHidden?: boolean }) => <ChevronRightIcon aria-hidden className={cn('size-3 shrink-0 text-muted-foreground/70 transition-transform group-aria-expanded/fold:rotate-90', isHidden && 'invisible')} />;
const pressed = 'group/fold flex min-w-0 flex-1 items-center gap-2.5 text-left outline-none focus-visible:ring-3 focus-visible:ring-ring/50';
const unfold = 'h-(--collapsible-panel-height) overflow-hidden transition-[height] duration-200 motion-reduce:transition-none data-ending-style:h-0 data-starting-style:h-0';

type CardProps = Line & Folds & {
  /** It opens a screen and folds nothing. */
  go?(): void;
  /** A button of its own, at the end of the line. */
  action?: ReactNode;
  /** Under the line, also while it is folded. */
  footer?: ReactNode;
  /** What a reader hears of the line, when its words are not enough. */
  label?: string;
  /** A light goes round it: the agent is in it now, or waits for the person. */
  glow?: Glow;
};

/** One line that folds what is under it: a run of steps, a delegation, a preparation, an execution. */
export function FoldCard({ children, open, setOpen, startsOpen, go, action, footer, label, glow, icon, ...line }: CardProps) {
  const face = <><CardMark status={line.status} icon={icon} /><Words {...line} /><Chevron isHidden={go === undefined && !children} /></>;
  const shape = cn(pressed, 'min-h-7.5 rounded-lg px-3 py-0.5', (go || children) && 'cursor-pointer');
  return (
    <Collapsible open={open} defaultOpen={startsOpen} onOpenChange={setOpen} className={cn('relative w-full min-w-0 rounded-lg bg-foreground/4.5 text-[0.8125rem] font-semibold transition-colors', (go || children) && 'has-[[data-line]:hover]:bg-foreground/8')}>
      <div className="flex items-center">
        {go ? <Button data-line variant="ghost" aria-label={label} className={cn(shape, 'h-auto shrink justify-start text-[0.8125rem] font-semibold hover:bg-transparent')} onClick={go}>{face}</Button> : children ? <CollapsibleTrigger data-line aria-label={label} className={shape}>{face}</CollapsibleTrigger> : <div className={shape}>{face}</div>}
        {action && <span className="flex shrink-0 items-center gap-1 pr-2">{action}</span>}
      </div>
      {children && <CollapsibleContent className={unfold}><div className="flex flex-col px-3 pb-2 text-sm font-normal">{children}</div></CollapsibleContent>}
      {footer && <div className="px-3 pb-2 text-sm font-normal">{footer}</div>}
      {glow && <GlowEdge is={glow} />}
    </Collapsible>
  );
}

/** A line inside a `FoldCard`: one step, that can open too. */
export function FoldRow({ children, open, setOpen, startsOpen, icon, ...line }: Line & Folds) {
  const shape = cn(pressed, 'min-h-6.5 w-full rounded-md text-xs font-medium');
  const face = <><RowMark status={line.status} icon={icon} /><Words {...line} /><Chevron isHidden={!children} /></>;
  if (!children) return <div className={shape}>{face}</div>;
  return (
    <Collapsible open={open} defaultOpen={startsOpen} onOpenChange={setOpen} className="min-w-0">
      <CollapsibleTrigger className={cn(shape, 'cursor-pointer')}>{face}</CollapsibleTrigger>
      <CollapsibleContent className={unfold}><div className="py-1.5 pl-7">{children}</div></CollapsibleContent>
    </Collapsible>
  );
}
