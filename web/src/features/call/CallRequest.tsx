import { Button } from '@/components/ui/button';
import type { Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;

/** What the agent of the call asks for. A question is answered in its conversation. */
export function CallRequest({ calls, request, see }: { calls: Calls; request: NonNullable<ReturnType<Calls['state']>['request']>; see(): void }) {
  const isQuestion = request.questions !== undefined;
  const answer = (allow: boolean) => void calls.answer(allow).catch(() => {}); // what it asks for stays
  return (
    <div role="alert" className="flex flex-col gap-2 rounded-lg border bg-background p-3 text-sm">
      <span className="font-medium">{isQuestion ? copy.callsAsksQuestion(locale) : copy.callsAsks(locale)}</span>
      <span className="line-clamp-3 text-xs break-words text-muted-foreground">{isQuestion ? request.questions![0]?.question : [request.tool, request.arg].filter(Boolean).join(' ')}</span>
      <span className="flex justify-end gap-2">
        {isQuestion ? <Button size="sm" onClick={see}>{copy.callsAnswer(locale)}</Button> : (
          <>
            <Button variant="outline" size="sm" onClick={() => answer(false)}>{copy.callsReject(locale)}</Button>
            <Button size="sm" onClick={() => answer(true)}>{copy.callsAllow(locale)}</Button>
          </>
        )}
      </span>
    </div>
  );
}
