import { useSyncExternalStore } from 'react';
import { ArrowLeftIcon, ArrowRightIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;

/** Back and forward through what was open: over the sidebar, and over the page while there is no sidebar. */
export function HistoryButtons({ where }: { where: Navigation }) {
  useSyncExternalStore(where.subscribe, where.state);
  return (
    <div className="flex shrink-0 text-muted-foreground">
      <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutBack(locale)} title={copy.shortcutBack(locale)} disabled={where.hasBack() === false} onClick={where.back}><ArrowLeftIcon /></Button>
      <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutForward(locale)} title={copy.shortcutForward(locale)} disabled={where.hasForward() === false} onClick={where.forward}><ArrowRightIcon /></Button>
    </div>
  );
}
