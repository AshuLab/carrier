import { useSyncExternalStore } from 'react';
import { ChevronLeftIcon, ChevronRightIcon } from '@/components/icons';
import { Capsule } from '@/components/Capsule';
import { Button } from '@/components/ui/button';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;

/** In their place, while something is open over the page of the header: the way back to it. */
export const BackButton = ({ words, back }: { words: string; back(): void }) => <Capsule><Button variant="ghost" size="icon-sm" aria-label={words} title={words} onClick={back}><ChevronLeftIcon /></Button></Capsule>;

/** Back and forward through what was open. */
export function HistoryButtons({ where }: { where: Navigation }) {
  useSyncExternalStore(where.subscribe, where.state);
  return (
    <Capsule>
      <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutBack(locale)} title={copy.shortcutBack(locale)} disabled={where.hasBack() === false} onClick={where.back}><ChevronLeftIcon /></Button>
      <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutForward(locale)} title={copy.shortcutForward(locale)} disabled={where.hasForward() === false} onClick={where.forward}><ChevronRightIcon /></Button>
    </Capsule>
  );
}
