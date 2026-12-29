import { ArrowRightIcon, ArrowUpRightIcon, CornerDownLeftIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Facts } from '@/components/Facts';
import { FoldCard } from '@/components/FoldCard';
import type { Reading, Row } from '../../core/chat/feed/rows.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { SAID } from './go-to-quote.ts';
import { Markdown } from './Markdown.tsx';

const locale = navigator.language;

/** What the agent gave to another: a session it made or a run on another agent. `open` is absent for one on a host this client does not have. */
export function HandedOver({ row, open }: { row: Row<'handedOver'>; open?(sessionId: string): void }) {
  const { made, agent, model, effort, project, task, to, status, problem, host } = row;
  const isSession = made === 'session';
  const onHost = host && copy.chatReferenceOnHost(locale, { host });
  const where = isSession ? (project ? copy.chatHandOverWhereProject(locale, { name: project }) : copy.chatHandOverWhereSession(locale)) : copy.chatHandOverWhereRun(locale);
  const permissions = isSession ? (host ? copy.chatHandOverPermissionsHost(locale) : copy.chatHandOverPermissionsSession(locale)) : copy.chatHandOverPermissionsRun(locale);
  return (
    <FoldCard
      status={status === 'running' ? 'running' : problem || status === 'failed' ? 'failed' : 'done'} icon={<ArrowUpRightIcon />} startsOpen={status === 'running'}
      title={[made === 'session' ? copy.chatHandOverSession(locale) : copy.chatHandOverRun(locale), made === 'run' && agent].filter(Boolean).join(' ')} summary={[onHost, made === 'session' && agent, model, effort].filter(Boolean).join(' · ')}
      action={to && open && <Button variant="ghost" size="icon-xs" aria-label={copy.chatReferenceOpen(locale)} title={copy.chatReferenceOpen(locale)} onClick={() => open(to)}><ArrowRightIcon /></Button>}
      footer={problem && <p role="alert" className="text-destructive">{problem}</p>}
    >
      <Facts facts={[
        ...(task ? [{ label: copy.chatDelegationTask(locale), value: <span className="whitespace-pre-wrap">{task}</span> }] : []),
        ...(agent ? [{ label: copy.chatHandOverRunsOn(locale), value: [agent, model, effort].filter(Boolean).join(' · ') }] : []),
        { label: copy.chatHandOverWhere(locale), value: [where, onHost].filter(Boolean).join(' · ') },
        { label: copy.chatHandOverPermissions(locale), value: permissions },
      ]} />
    </FoldCard>
  );
}

const readings: Record<Exclude<Reading, 'unread'>, string> = { pending: copy.chatHandBackWaiting(locale), waiting: copy.chatHandBackWaiting(locale), read: copy.chatHandBackRead(locale), sent: copy.chatHandBackSent(locale) };

/** What came back from one of them. `read` gives the agent an answer it was never told. */
export function HandedBack({ row: { event, reading }, isBusy, open, read }: { row: Row<'handedBack'>; isBusy: boolean; open?(sessionId: string): void; read(): void }) {
  const { title, outcome, answer, session, run, serverId, host } = event;
  const onHost = serverId !== undefined && (host ? copy.chatReferenceOnHost(locale, { host }) : copy.chatReferenceAnotherHost(locale));
  const openWords = run ? copy.chatHandBackViewRun(locale) : copy.chatReferenceOpen(locale);
  const state = { ok: copy.chatHandBackAnswered(locale), failed: copy.chatFailed(locale), needs_you: copy.chatDelegationNeedsYou(locale) }[outcome];
  return (
    <FoldCard
      status={outcome === 'failed' ? 'failed' : 'done'} icon={<CornerDownLeftIcon />} title={title || copy.chatReferenceUntitled(locale)} summary={[onHost, reading && reading !== 'unread' && readings[reading]].filter(Boolean).join(' · ')}
      time={<Badge variant={outcome === 'failed' ? 'destructive' : outcome === 'needs_you' ? 'warning' : 'secondary'}>{state}</Badge>}
      action={open && <Button variant="ghost" size="icon-xs" aria-label={openWords} title={openWords} onClick={() => open(session)}><ArrowRightIcon /></Button>}
      footer={reading === 'unread' && <Button size="sm" disabled={isBusy} title={isBusy ? copy.chatHandBackReadItBusy(locale) : undefined} onClick={read}>{copy.chatHandBackReadIt(locale)}</Button>}
    >
      <div {...{ [SAID]: '' }}><Markdown text={answer} /></div>
    </FoldCard>
  );
}
