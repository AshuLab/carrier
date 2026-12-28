import * as copy from '../../core/copy/copy.generated.ts';
import { broughtBy, changeOf, sessionCall, stepKind, type SessionAction, type StepKind } from '../../core/chat/call-steps.ts';
import type { Call, Row, Thought } from '../../core/chat/feed/rows.ts';

// What a run of tools says, as the Mac app does (`apple/Sources/CarrierCore/Chat/ChatToolGroups.swift`).

const locale = navigator.language;
type Run = Pick<Row<'tools'>, 'calls' | 'thoughts' | 'subagents' | 'erred' | 'since'>;
export type Step = { thought: Thought } | { call: Call };

/** `mcp__linear__create_issue` is `create_issue` on `linear`. */
const mcpOf = (tool: string) => /^mcp__(.+?)__(.+)$/.exec(tool)?.slice(1) as [string, string] | undefined;
/** The title of another session, while it is known. */
export type TitleOf = (sessionId: string) => string | undefined;
const verbs: Record<SessionAction, string> = { read: copy.chatReachRead(locale), send: copy.chatReachSent(locale), stop: copy.chatReachStopped(locale), list: copy.chatReachListed(locale) };
export function callLabel(call: Call): string {
  const session = sessionCall(call);
  return session ? verbs[session.does] : (mcpOf(call.tool)?.[1] ?? (call.tool || copy.chatToolUnnamed(locale)));
}
export function callSubject(call: Call, titleOf?: TitleOf): string {
  const session = sessionCall(call);
  if (session) return session.id === undefined ? '' : (titleOf?.(session.id) ?? copy.chatReachGone(locale));
  return mcpOf(call.tool)?.[0] ?? call.arg;
}

/** What a call gave, in few words: "212 lines", "+3 −1". */
export function resultWords(call: Call): string {
  const { status, output, kind } = call;
  if (status === 'running') return '';
  if (status !== 'ok') return status === 'failed' ? copy.chatResultFailed(locale) : copy.chatResultStopped(locale);
  const session = sessionCall(call);
  const brought = session && broughtBy(call, session);
  if (brought) return 'said' in brought ? copy.chatReachMessages(locale, { count: brought.said.length }) : copy.chatReachSessions(locale, { count: brought.listed.length });
  if (session) return copy.chatResultDone(locale);
  if (output.length === 0) return ''; // not every provider says what a call gave
  if (kind === 'read') return copy.chatResultLines(locale, { count: output.length });
  if (kind === 'search') return copy.chatResultMatches(locale, { count: output.filter((line) => line.trim() !== '').length });
  const change = changeOf(call);
  const count = (sign: '+' | '-') => change.filter((row) => row.sign === sign).length;
  return change.length > 0 ? `+${count('+')} −${count('-')}` : '';
}

const states: Record<string, string> = { working: copy.chatReachWorking(locale), waiting_approval: copy.chatReachWaiting(locale), preparing: copy.chatReachPreparing(locale) };
/** What a call on another session opens to: what it said there, what it read or what it listed, and first why it failed. */
export function sessionDetail(call: Call): string[] {
  const session = sessionCall(call);
  if (session === undefined) return [];
  const sent = session.message?.split('\n') ?? [];
  if (call.status === 'failed') return [...call.output, ...sent];
  const brought = broughtBy(call, session);
  if (brought === undefined) return sent;
  if ('said' in brought) return brought.said.map(({ mine, text }) => (mine ? `> ${text}` : text)).join('\n\n').split('\n');
  return brought.listed.length === 0 ? [copy.chatReachNoSessions(locale)] : brought.listed.map(({ title, state = '' }) => [title ?? copy.chatReferenceUntitled(locale), states[state]].filter(Boolean).join(' · '));
}

export const isWorking = ({ calls, subagents }: Run) => [...calls, ...subagents].some(({ status }) => status === 'running');
export const failures = ({ calls }: Run) => calls.filter(({ status }) => status === 'failed').length;
export const stepCount = ({ calls, thoughts, subagents }: Run) => calls.length + thoughts.length + subagents.length;

export function runTitle(run: Run): string {
  const { calls, subagents, erred } = run;
  if (isWorking(run)) return copy.chatGroupWorking(locale);
  if (erred) return copy.chatFailed(locale);
  if (calls.length === 0) return subagents.length === 0 ? copy.chatGroupThought(locale) : copy.chatGroupWorked(locale);
  if (calls.some(({ kind }) => kind === 'edit')) return copy.chatGroupChanged(locale);
  return calls.every(({ kind }) => kind === 'read' || kind === 'search') ? copy.chatGroupExplored(locale) : copy.chatGroupWorked(locale);
}

/** "3 thoughts · 2 files read · 1 command". */
export function runSummary({ calls, thoughts, subagents }: Run): string {
  const of = (kind: StepKind) => calls.filter((call) => stepKind(call) === kind);
  const parts: [number, (locale: string, args: { count: number }) => string][] = [
    [thoughts.length, copy.chatSummaryThoughts], [of('read').length, copy.chatSummaryFilesRead], [of('search').length, copy.chatSummarySearches],
    [new Set(of('edit').map(({ id, arg }) => arg || id)).size, copy.chatSummaryFilesChanged], [of('shell').length, copy.chatSummaryCommands], 
    [of('session-read').length, copy.chatSummarySessionsRead], [of('session-send').length, copy.chatSummarySessionsSent], [of('session-stop').length, copy.chatSummarySessionsStopped], [of('session-list').length, copy.chatSummarySessionLists],
    [of('mcp').length, copy.chatSummaryMcpCalls], [subagents.length, copy.chatSummarySubagents], [of('skill').length, copy.chatSummarySkills], [of('web').length, copy.chatSummaryWebLookups], [of('image').length, copy.chatSummaryImages], [of('other').length, copy.chatSummaryOtherTools],
  ];
  return parts.flatMap(([count, words]) => (count === 0 ? [] : [words(locale, { count })])).join(' · ');
}

/** What the agent does now. */
function doingOnSession({ does, id }: { does: SessionAction; id?: string }, titleOf?: TitleOf): string {
  if (does === 'list' || id === undefined) return copy.chatDoingSessionList(locale);
  const title = titleOf?.(id);
  const [known, unknown] = { read: [copy.chatDoingSession, copy.chatDoingSessionUnknown] as const, send: [copy.chatDoingSessionSend, copy.chatDoingSessionSendUnknown] as const, stop: [copy.chatDoingSessionStop, copy.chatDoingSessionStopUnknown] as const }[does];
  return title === undefined ? unknown(locale) : known(locale, { title });
}
export function doingWords({ calls, subagents }: Run, titleOf?: TitleOf): string {
  if (subagents.some(({ status }) => status === 'running')) return copy.chatGroupWaitingForThem(locale);
  const call = calls.findLast(({ status }) => status === 'running');
  if (call === undefined) return copy.chatToolThinking(locale);
  const session = sessionCall(call);
  if (session) return doingOnSession(session, titleOf);
  if (call.kind === 'mcp') return callLabel(call);
  const [kind, tool] = [call.kind, callLabel(call)];
  return call.arg === '' ? copy.chatDoing(locale, { kind, tool }) : copy.chatDoingOn(locale, { kind, tool, arg: call.arg });
}

export const startedAt = ({ calls, thoughts, subagents, since }: Run) => since ?? Math.min(...[calls[0]?.startedAt, thoughts[0]?.at, subagents[0]?.startedAt].filter((at) => at !== undefined));
/** How long it took; undefined while it goes on, and for a thought alone, which has no span. */
export function runMs(run: Run): number | undefined {
  const { calls, thoughts, subagents } = run;
  if (isWorking(run)) return undefined;
  const ms = Math.max(...[...calls, ...subagents].map(({ endedAt }) => endedAt ?? 0), ...thoughts.map(({ at }) => at)) - startedAt(run);
  return ms > 0 ? ms : undefined;
}

/** Its thoughts and calls, in the order they happened. */
export const stepsOf = ({ calls, thoughts }: Run): Step[] =>
  [...calls, undefined].flatMap((call, at, all) => {
    const before = thoughts.filter((thought) => (at === all.length - 1 ? thought.before >= at : thought.before === at)).map((thought) => ({ thought }));
    return call === undefined ? before : [...before, { call }];
  });
