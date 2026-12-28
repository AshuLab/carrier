import { cn } from 'cn';
import { EyeOffIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import type { Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { CallFace } from '../call/CallFace.tsx';
import { CallRequest } from '../call/CallRequest.tsx';

const locale = navigator.language;
type Props = { calls: Calls; showsWords: boolean; /** Until the next call. */ hide?: () => void; openCall: () => void };

/** The call over the other apps: the same as in the sidebar, and over it what the agent asks for or says. */
export function CallControl({ calls, showsWords, hide, openCall }: Props) {
  const { request, caption } = useSyncExternalStore(calls.subscribe, calls.state);
  const words = showsWords && caption ? caption : undefined;
  return (
    <div className={cn('flex flex-col gap-1.5 p-1', request || words ? 'w-85' : 'w-59')}>
      {request ? <CallRequest calls={calls} request={request} see={openCall} /> : words && (
        <div className="px-2.5 pt-1.5">
          <p className="truncate text-xs text-muted-foreground">{words.about ?? copy.callsOperator(locale)}</p>
          <p className="line-clamp-5 text-sm">{words.text}</p>
        </div>
      )}
      <div className="flex items-center">
        <CallFace calls={calls} see={openCall} isBare className="flex-1" />
        {hide && <Button variant="ghost" size="icon-sm" className="rounded-full" aria-label={copy.callsWidgetHide(locale)} title={copy.callsWidgetHide(locale)} onClick={hide}><EyeOffIcon /></Button>}
      </div>
    </div>
  );
}
