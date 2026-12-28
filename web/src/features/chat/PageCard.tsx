import { MaximizeIcon } from '@/components/icons';
import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import * as copy from '../../core/copy/copy.generated.ts';
import { HtmlPage, type PageOf } from './HtmlPage.tsx';

const locale = navigator.language;
const FIRST = 240;

/** An HTML page the agent shows: its title over the page itself, as tall as its content up to a limit, and large on Expand. */
export function PageCard({ title, ...page }: PageOf) {
  const [height, setHeight] = useState(FIRST);
  const [isLarge, setLarge] = useState(false);
  return (
    <Card size="sm" className="gap-0 py-0">
      <div className="flex items-center gap-2 border-b bg-muted/50 py-1 pr-1 pl-3">
        <span className="min-w-0 flex-1 truncate text-xs font-medium">{title}</span>
        <Button variant="ghost" size="icon-sm" aria-label={`${copy.chatPageExpand(locale)}, ${title}`} title={copy.chatPageExpand(locale)} onClick={() => setLarge(true)}><MaximizeIcon /></Button>
      </div>
      <div style={{ height }}><HtmlPage title={title} {...page} measured={setHeight} /></div>
      <Dialog open={isLarge} onOpenChange={setLarge}>
        <DialogContent className="flex h-[calc(100%-3rem)] flex-col gap-0 overflow-hidden p-0 sm:max-w-[calc(100%-3rem)]">
          <DialogHeader className="border-b px-4 py-3"><DialogTitle className="truncate pr-8 text-sm">{title}</DialogTitle></DialogHeader>
          <div className="min-h-0 flex-1"><HtmlPage title={title} {...page} /></div>
        </DialogContent>
      </Dialog>
    </Card>
  );
}
