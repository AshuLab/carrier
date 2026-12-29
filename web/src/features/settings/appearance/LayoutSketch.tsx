import { cn } from 'cn';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
const line = 'rounded-full bg-foreground/20';
const fill = 'bg-foreground/8';

/** The window in small, as the layout is now. */
export function LayoutSketch({ cards, border, glass, solid }: { cards: boolean; border: boolean; glass: boolean; solid: boolean }) {
  const card = cn(cards && 'rounded-lg', cards && border && 'ring-1 ring-foreground/20');
  return (
    <div role="img" aria-label={copy.appearanceLayoutPreview(locale)} className={cn('flex h-55 w-90 max-w-full overflow-hidden rounded-xl border', cards && 'gap-1.5 p-1.5', cards && solid === false ? 'bg-sidebar' : 'bg-background')}>
      <div className={cn('flex w-1/4 shrink-0 flex-col gap-2 p-2', solid && ['bg-sidebar', cards ? card : 'border-r'])}>
        <span className="mb-1.5 flex gap-1.5">{['bg-red-500', 'bg-yellow-500', 'bg-green-500'].map((color) => <i key={color} className={cn('size-2 rounded-full', color)} />)}</span>
        <span className={cn('rounded-md p-1.5', fill)}><i className={cn('block h-1.5 w-4/5', line)} /></span>
        {['w-3/4', 'w-3/5', 'w-1/2'].map((width) => <i key={width} className={cn('mx-1.5 my-1 h-1.5', width, line)} />)}
      </div>
      <div className={cn('flex min-w-0 flex-1 flex-col gap-2.5 p-3', cards && 'bg-background', card)}>
        <span className="flex items-center gap-2"><i className={cn('h-3.5 w-8 rounded-full', fill)} /><i className={cn('h-1.5 w-14', line)} /><i className={cn('ml-auto size-3.5 rounded-full', fill)} /><i className={cn('size-3.5 rounded-full', fill)} /></span>
        <i className="h-5 w-1/3 self-end rounded-md bg-primary/30" />
        <i className={cn('h-1.5 w-3/4', line)} />
        <i className={cn('h-1.5 w-3/5', line)} />
        <span className={cn('mt-auto flex h-6 items-center justify-end rounded-full px-1', glass ? 'bg-foreground/4 shadow-sm ring-1 ring-foreground/10' : 'border border-foreground/20 bg-muted')}><i className="size-3.5 rounded-full bg-primary" /></span>
      </div>
    </div>
  );
}
