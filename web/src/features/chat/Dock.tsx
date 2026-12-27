import { useSyncExternalStore, type ReactNode } from 'react';
import { Alert, AlertAction, AlertDescription, AlertTitle } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import type { OpenConversation } from '../../core/chat/conversations.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { ApprovalCard } from './ApprovalCard.tsx';
import { Composer } from './Composer.tsx';
import type { ConversationProps } from './ConversationPage.tsx';
import { widthOf } from './Feed.tsx';
import { QueuedMessage } from './QueuedMessage.tsx';

const locale = navigator.language;
type Props = ConversationProps & OpenConversation & { context?: { tokens: number; window?: number }; run(action: Promise<unknown>): void };

/** Under the conversation: what waits for the person, what is wrong, and the box. */
export function Dock({ host, otherHost, preferences, aside, openSession: { sessionId }, cancelled, open, conversation, box, context, run }: Props) {
  const { session, approvals, gone, refused, loaded } = useSyncExternalStore(conversation.subscribe, conversation.state);
  const { problem, optionProblem, queued } = useSyncExternalStore(box.subscribe, box.state);
  const { sessions } = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const [approval] = approvals;
  const parent = session?.parentSessionId;
  const problems = [...new Set([problem, optionProblem, refused].flatMap((one) => (one ? [one.message] : [])))];
  const notice = (title: string, detail: string, action?: ReactNode) => <Alert><AlertTitle>{title}</AlertTitle><AlertDescription>{detail}</AlertDescription>{action && <AlertAction>{action}</AlertAction>}</Alert>;
  return (
    <div className={`${widthOf(chosen)} flex shrink-0 flex-col gap-2 px-6 pb-4`}>
      {session?.preparation === 'failed' && <Button className="self-start" size="sm" onClick={() => run(conversation.retryPreparation())}>{copy.epicsTryAgain(locale)}</Button>}
      {session?.preparation === 'running' && <Button className="self-start" variant="outline" size="sm" onClick={() => run(conversation.cancelPreparation().then((plan) => plan && cancelled(plan)))}>{copy.alertCancel(locale)}</Button>}
      {problems.map((words) => <Alert key={words} variant="destructive"><AlertDescription>{words}</AlertDescription>{problem?.message === words && <AlertAction><Button variant="ghost" size="xs" onClick={box.clearProblem}>{copy.explorerFileChangedDismiss(locale)}</Button></AlertAction>}</Alert>)}
      {approval && <ApprovalCard key={approval.approvalId} approval={approval} behind={approvals.length - 1} answer={(choiceId, answers) => conversation.answer(approval.approvalId, choiceId, answers).catch((error: Error) => run(Promise.reject(error)))} />}
      {queued && <QueuedMessage box={box} host={host.connection} message={queued} isAsking={approval !== undefined} />}
      {gone && notice('This session was deleted', 'What was read of it stays here.')}
      {loaded && gone === false && session?.archived && notice(copy.chatArchivedTitle(locale), copy.chatArchivedDetail(locale), <Button size="sm" onClick={() => run(host.sessionActions.restore(sessionId))}>{copy.sessionResume(locale)}</Button>)}
      {parent && <Button variant="outline" size="sm" className="self-center" onClick={() => open(parent)}>{copy.chatReferenceOpen(locale)}</Button>}
      {gone === false && box.takesMessages() && <Composer {...{ box, conversation, sessionId, sessions, preferences, aside, context, otherHost, run }} catalog={host.catalog} usage={host.usage} />}
    </div>
  );
}
