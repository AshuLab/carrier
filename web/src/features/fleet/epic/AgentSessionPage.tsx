import { Fragment, useEffect, useRef } from 'react';
import { Badge } from '@/components/ui/badge';
import { EmptyLine } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { Card } from '@/components/ui/card';
import { Marker, MarkerContent } from '@/components/ui/marker';
import { MessageScroller, MessageScrollerButton, MessageScrollerContent, MessageScrollerProvider, MessageScrollerViewport } from '@/components/ui/message-scroller';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { EpicActions } from '../../../core/fleet/epics/actions.ts';
import type { EpicAnswers } from '../../../core/fleet/epics/answers.ts';
import type { Fleet } from '../../../core/fleet/fleet.ts';
import type { HostConnection } from '../../../../../src/client/host/host.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import { widthOf } from '../../chat/Feed.tsx';
import { ReadOnlyNote } from '../../chat/ReadOnlyNote.tsx';
import { AgentIdentity } from './AgentIdentity.tsx';
import { GivenAnswer } from './AgentRow.tsx';
import { askerOf, type AgentSession } from './agent-session.ts';
import { AnswerPiece } from './AnswerPiece.tsx';
import { Execution } from './Execution.tsx';
import type { ShownEpic } from './useEpic.ts';

const locale = navigator.language;
type Props = { fleet: Fleet; session?: AgentSession; shown: ShownEpic; actions: EpicActions; answers: EpicAnswers; host: HostConnection; chosen: Preferences; back(): void };

/** All that one agent did in an epic, to read; with the box when it is the one that asks. */
export function AgentSessionPage({ fleet, session, shown, actions, answers, host, chosen, back }: Props) {
  const { epic, detail, steps, input: { history }, isRead, isOff, isStopping, question, box } = shown;
  const asker = epic && session && askerOf(session, epic, steps);
  const isWorking = session?.agent.isWorking === true;
  const note = steps.find(({ agents }) => agents.some(({ id }) => session?.runs.some((run) => run.id === id)))?.note;
  const given = steps.flatMap((step) => step.answers);
  const page = useRef<HTMLDivElement>(null);
  useEffect(() => page.current?.focus({ preventScroll: true }), []); // Esc goes back from the start
  return (
    <div
      ref={page} className="flex min-h-0 flex-1 flex-col outline-none" tabIndex={-1}
      onKeyDown={({ key, defaultPrevented }) => key === 'Escape' && defaultPrevented === false && back()}
    >
      <MessageScrollerProvider autoScroll={isWorking && chosen['chat.followOutput']} defaultScrollPosition={isWorking ? 'end' : 'start'}>
        <MessageScroller className="flex-1">
          <MessageScrollerViewport>
            <MessageScrollerContent className={`${widthOf(chosen)} gap-4 p-5`}>
              {session === undefined && (isOff ? <EmptyLine>{copy.epicsSessionFleetOff(locale)}</EmptyLine> : isRead ? <EmptyLine>{copy.epicsSessionNoTranscript(locale)}</EmptyLine> : <EmptyLine isLoading>{copy.chatLoading(locale)}</EmptyLine>)}
              {session && <Card size="sm" className="flex-row items-center gap-2 px-3"><AgentIdentity agent={session.agent} /><span className="ml-auto flex shrink-0 gap-1">{session.agent.attempt && <Badge variant="secondary">{session.agent.attempt}</Badge>}{session.isCut && <Badge variant="secondary">{copy.fleetOffCut(locale)}</Badge>}</span></Card>}
              {session?.runs.map((run, at) => (
                <Fragment key={run.id}>
                  {run.cut && <Marker variant="separator"><MarkerContent>{run.cut}</MarkerContent></Marker>}
                  <Execution {...{ fleet, detail, chosen, isOff }} run={history.find(({ executionId }) => executionId === run.id)!} history={history} answers={run.answers} isLast={at === session.runs.length - 1} />
                  {run.failure && <Problem>{run.failure}</Problem>}
                  {given.filter(({ above }) => above === run.id).map((answer) => <GivenAnswer key={answer.at} answer={answer} />)}
                </Fragment>
              ))}
            </MessageScrollerContent>
          </MessageScrollerViewport>
          <MessageScrollerButton />
        </MessageScroller>
      </MessageScrollerProvider>
      <div className="shrink-0 px-6 py-3">
        <div className={`${widthOf(chosen)} flex flex-col gap-2`}>
          {note && <p role="status" className="text-xs text-muted-foreground">{note}</p>}
          {epic && asker && question && box ? <AnswerPiece key={box.stop} {...{ question, box, answers, asker, host, chosen, epic, actions, isStopping, isOff }} /> : <ReadOnlyNote words={copy.epicsSessionReadOnly(locale)} />}
        </div>
      </div>
    </div>
  );
}
