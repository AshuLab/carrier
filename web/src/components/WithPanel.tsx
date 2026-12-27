import { cn } from 'cn';
import type { ReactNode } from 'react';
import { useIsMobile } from '@/hooks/use-mobile';
import { ResizableHandle, ResizablePanel, ResizablePanelGroup } from '@/components/ui/resizable';

type Props = { /** At its right; nothing when it is closed. */ panel: ReactNode; /** What a reader hears of the line that resizes it. */ label: string; size: number; /** The panel has the whole room; what is on screen stays, out of sight. */ isFull?: boolean; children: ReactNode };

/** What is on screen and a panel beside it that the person can resize; what is on screen keeps the room it needs. In a narrow window the panel goes under it. */
export function WithPanel({ panel, label, size, isFull, children }: Props) {
  const isNarrow = useIsMobile();
  return (
    <div className="min-h-0 flex-1">
      <ResizablePanelGroup key={String(isNarrow)} orientation={isNarrow ? 'vertical' : 'horizontal'} className={cn(panel && isFull && '*:first:hidden! *:last:grow!')}>
        <ResizablePanel id="content" minSize={isNarrow ? 160 : 440} className="flex min-w-0 flex-col">{children}</ResizablePanel>
        {panel && !isFull && <ResizableHandle aria-label={label} />}
        {panel && <ResizablePanel id="panel" minSize={isNarrow ? 160 : 300} defaultSize={isNarrow ? '50' : size} groupResizeBehavior="preserve-pixel-size" className="flex min-w-0 flex-col">{panel}</ResizablePanel>}
      </ResizablePanelGroup>
    </div>
  );
}
