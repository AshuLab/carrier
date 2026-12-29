import { ExternalLinkIcon, MaximizeIcon } from '@/components/icons';
import { useState } from 'react';
import { useAsk } from '@/components/Ask';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { HtmlPage, type PageOf } from './HtmlPage.tsx';

const locale = navigator.language;
const FIRST = 240;

/** An HTML page the agent shows: its title over the page itself, as tall as its content up to a limit, and large on Expand. */
export function PageCard({ title, inBrowser, ...page }: PageOf & { /** Absent when its file is on another machine. */ inBrowser?(): void }) {
  const [height, setHeight] = useState(FIRST);
  const [isLarge, setLarge] = useState(false);
  const ask = useAsk();
  const open = async () => {
    const isYes = await ask({ title: copy.chatPageBrowserTitle(locale), detail: copy.chatPageBrowserNote(locale), action: copy.chatPageLinkOpen(locale) });
    if (isYes !== undefined) inBrowser?.();
  };
  const openButton = inBrowser && <Button variant="ghost" size="icon-sm" aria-label={`${copy.chatPageLinkOpen(locale)}, ${title}`} title={copy.chatPageLinkOpen(locale)} onClick={() => void open()}><ExternalLinkIcon /></Button>;
  return (
    <Card size="sm" className="gap-0 py-0">
      <div className="flex items-center gap-2 border-b bg-muted/50 py-1 pr-1 pl-3">
        <span className="min-w-0 flex-1 truncate text-xs font-medium">{title}</span>
        {openButton}
        <Button variant="ghost" size="icon-sm" aria-label={`${copy.chatPageExpand(locale)}, ${title}`} title={copy.chatPageExpand(locale)} onClick={() => setLarge(true)}><MaximizeIcon /></Button>
      </div>
      <div style={{ height }}><HtmlPage title={title} {...page} measured={setHeight} /></div>
      <Dialog open={isLarge} onOpenChange={setLarge}>
        <DialogContent className="flex h-[calc(100%-3rem)] flex-col gap-0 overflow-hidden p-0 sm:max-w-[calc(100%-3rem)]">
          <DialogHeader className="flex-row items-center border-b py-2 pr-12 pl-4"><DialogTitle className="min-w-0 flex-1 truncate text-sm leading-7">{title}</DialogTitle>{openButton}</DialogHeader>
          <div className="min-h-0 flex-1"><HtmlPage title={title} {...page} /></div>
        </DialogContent>
      </Dialog>
    </Card>
  );
}
