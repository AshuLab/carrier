import { ArchiveIcon, ChevronLeftIcon, SleepIcon, Trash2Icon } from '@/components/icons';
import { useState, useSyncExternalStore, type ReactNode } from 'react';
import { Notice, Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import { Refused } from '../../../../src/client/connection/service.ts';
import type { OpenConversation } from '../../core/chat/conversations.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { ApprovalCard } from './ApprovalCard.tsx';
import { Composer } from './Composer.tsx';
import type { ConversationProps } from './ConversationPage.tsx';
import { widthOf } from './Feed.tsx';
import { QueuedMessage } from './QueuedMessage.tsx';
import { ReadOnlyNote } from './ReadOnlyNote.tsx';

const locale = navigator.language;
type Props = ConversationProps & OpenConversation & { context?: { tokens: number; window?: number }; run(action: Promise<unknown>): void };

/** Under the conversation: what waits for the person, what is wrong, and the box. */
export function Dock({ host, where, otherHost, preferences, aside, dictation, openSession: { sessionId }, cancelled, open, conversation, box, context, run }: Props) {
  const { session, approvals, gone, refused, loaded } = useSyncExternalStore(conversation.subscribe, conversation.state);
  const { problem, optionProblem, queued, sending, chosen: picked } = useSyncExternalStore(box.subscribe, box.state);
  const { sessions } = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const [approval] = approvals;
  const [small, setSmall] = useState<string>();
  const isAsleep = session !== undefined && session.live === false && session.archived === false && session.preparation === null && sending === undefined && gone === false;
  const parent = session?.parentSessionId;
  const isRefusedFor = (code: string) => [problem, optionProblem, refused].some((one) => one instanceof Refused && one.code === code);
  const isFolderGone = isRefusedFor('folder.missing');
  const problems = [...new Set([problem, optionProblem, refused].flatMap((one) => (one && !(one instanceof Refused && one.code === 'folder.missing') ? [one.message] : [])))];
  const notice = (icon: ReactNode, title: string, detail: string, action?: ReactNode) => <Notice icon={icon} title={title} action={action} className="border-transparent bg-foreground/4.5 text-xs *:data-[slot=alert-description]:text-xs [&>svg]:text-muted-foreground">{detail}</Notice>;
  return (
    <div className={`${widthOf(chosen)} flex shrink-0 flex-col gap-2 px-4 pb-4 md:px-10`}>
      {session?.preparation === 'failed' && <Button className="self-start" size="sm" onClick={() => run(conversation.retryPreparation())}>{copy.epicsTryAgain(locale)}</Button>}
      {session?.preparation === 'running' && <Button className="self-start" variant="outline" size="sm" onClick={() => run(conversation.cancelPreparation().then((plan) => plan && cancelled(plan)))}>{copy.alertCancel(locale)}</Button>}
      {problems.map((words) => <Problem key={words} action={problem?.message === words && <Button variant="ghost" size="xs" onClick={box.clearProblem}>{copy.explorerFileChangedDismiss(locale)}</Button>}>{words}</Problem>)}
      {isRefusedFor('agent.notLoggedIn') && <p className="text-xs text-muted-foreground">{copy.chatSignInHint(locale)}</p>}
      {approval && <ApprovalCard key={approval.approvalId} approval={approval} behind={approvals.length - 1} isSmall={small === approval.approvalId} setSmall={(isSmall) => setSmall(isSmall ? approval.approvalId : undefined)} answer={(choiceId, answers) => conversation.answer(approval.approvalId, choiceId, answers).catch((error: Error) => run(Promise.reject(error)))} />}
      {queued && <QueuedMessage box={box} host={host.connection} message={queued} isAsking={approval !== undefined} />}
      {gone && notice(<Trash2Icon />, copy.chatGoneTitle(locale), copy.chatGoneDetail(locale))}
      {loaded && gone === false && session?.archived && notice(<ArchiveIcon />, copy.chatArchivedTitle(locale), copy.chatArchivedDetail(locale), <Button size="sm" onClick={() => run(host.sessionActions.restore(sessionId))}>{copy.sessionResume(locale)}</Button>)}
      {isFolderGone && notice(<Trash2Icon />, copy.chatFolderGoneTitle(locale), copy.chatFolderGoneDetail(locale))}
      {isAsleep && isFolderGone === false && parent == null && notice(<SleepIcon />, copy.chatAsleepTitle(locale), Object.keys(picked).length > 0 ? copy.chatAsleepChosen(locale) : copy.chatAsleepDetail(locale))}
      {parent && <ReadOnlyNote words={copy.chatRunReadOnly(locale)}><Button variant="secondary" size="sm" onClick={() => open(parent)}><ChevronLeftIcon />{copy.chatSubagentBackToChat(locale)}</Button></ReadOnlyNote>}
      {gone === false && box.takesMessages() && <Composer {...{ box, conversation, sessionId, sessions, preferences, aside, dictation, context, otherHost, run }} escape={approval && queued === undefined ? () => setSmall(approval.approvalId) : undefined} host={host.connection} openDictation={() => where.settings.show('dictation')} openUsage={otherHost === undefined ? () => where.show('usage') : undefined} catalog={host.catalog} usage={host.usage} />}
    </div>
  );
}
