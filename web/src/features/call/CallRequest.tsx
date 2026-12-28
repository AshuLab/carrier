import { Button } from '@/components/ui/button';
import type { Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;

/** What the agent of the call asks for, over its buttons. A question is answered in its conversation. */
export function CallRequest({ calls, request: { questions, tool, arg }, see }: { calls: Calls; request: NonNullable<ReturnType<Calls['state']>['request']>; see(): void }) {
  const answer = (allow: boolean) => void calls.answer(allow).catch(() => {}); // what it asks for stays
  const wide = 'flex-1 rounded-full';
  return (
    <div role="alert" className="flex animate-in flex-col gap-0.5 px-2.5 pt-2 pb-1.5 duration-250 fade-in">
      <div className="flex items-center gap-1.5 text-[0.6875rem] text-muted-foreground">
        <span aria-hidden className="size-1.5 rounded-full bg-amber-500" /><span className="truncate">{questions ? copy.callsAsksQuestion(locale) : copy.callsAsks(locale)}</span>
        {questions === undefined && <Button variant="link" size="xs" className="ml-auto h-4 px-0 text-[0.6875rem] text-muted-foreground" onClick={see}>{copy.callsSeeMore(locale)}</Button>}
      </div>
      <p className="line-clamp-4 text-[0.8125rem] break-words">{questions ? questions[0]?.question : copy.chatApprovalAllow(locale, { tool: tool || copy.chatApprovalTheTool(locale) })}</p>
      {questions === undefined && arg && <p className="line-clamp-3 font-mono text-[0.6875rem] break-all text-muted-foreground" title={arg}>{arg}</p>}
      <div className="flex gap-1.5 pt-1.5">
        {questions ? <Button size="sm" className={wide} onClick={see}>{copy.callsAnswer(locale)}</Button> : (
          <>
            <Button variant="secondary" size="sm" className={wide} onClick={() => answer(false)}>{copy.callsReject(locale)}</Button>
            <Button size="sm" className={wide} onClick={() => answer(true)}>{copy.callsAllow(locale)}</Button>
          </>
        )}
      </div>
    </div>
  );
}
