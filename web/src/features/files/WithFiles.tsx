import type { ReactNode } from 'react';
import { ResizableHandle, ResizablePanel, ResizablePanelGroup } from '@/components/ui/resizable';
import * as copy from '../../core/copy/copy.generated.ts';

/** What is shown, and at its right the files when they are open; the conversation keeps the room it needs. */
export function WithFiles({ panel, children }: { panel: ReactNode; children: ReactNode }) {
  return (
    <div className="min-h-0 flex-1">
      <ResizablePanelGroup>
        <ResizablePanel id="conversation" minSize={440} className="flex min-w-0 flex-col">{children}</ResizablePanel>
        {panel && <ResizableHandle aria-label={copy.explorerResize(navigator.language)} />}
        {panel && <ResizablePanel id="files" minSize={316} defaultSize={420} groupResizeBehavior="preserve-pixel-size" className="flex min-w-0 flex-col">{panel}</ResizablePanel>}
      </ResizablePanelGroup>
    </div>
  );
}
