import { cn } from 'cn';
import { useMemo } from 'react';
import { SILENCE } from '../../../../src/client/audio/bands.ts';
import type { Calls } from '../../../../src/client/call/call.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { CallControl } from '../floating/CallControl.tsx';
import { Preview } from './Preview.tsx';

const locale = navigator.language;
const nothing = () => {};

/** The control over the other apps, in a call that does not exist. */
export function CallPreview({ shows, showsWords }: { shows: boolean; showsWords: boolean }) {
  const calls = useMemo(() => {
    const state = { phase: 'speaking', muted: false, answeredAt: Date.now() - 84_000, caption: { text: copy.callsWidgetPreviewSample(locale) } };
    return { subscribe: () => nothing, state: () => state, voice: () => SILENCE } as unknown as Calls;
  }, []);
  return <Preview><div inert className={cn('overflow-hidden rounded-[20px] border bg-popover text-popover-foreground', shows || 'opacity-40')}><CallControl calls={calls} showsWords={showsWords} openCall={nothing} /></div></Preview>;
}
