import type { ChipColor } from '@/components/KindChip';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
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
  return calls.every((call) => ['read', 'search', 'session-read', 'session-list'].includes(stepKind(call))) ? copy.chatGroupExplored(locale) : copy.chatGroupWorked(locale);
}

export type PartKind = StepKind | 'thought' | 'subagents';
/** Each kind of step there was, with how many: "3 thoughts", "2 files read". */
export function runParts({ calls, thoughts, subagents }: Run): { kind: PartKind; words: string }[] {
  const of = (kind: StepKind) => calls.filter((call) => stepKind(call) === kind);
  const words: Record<PartKind, (locale: string, args: { count: number }) => string> = {
    thought: copy.chatSummaryThoughts, read: copy.chatSummaryFilesRead, search: copy.chatSummarySearches, edit: copy.chatSummaryFilesChanged, shell: copy.chatSummaryCommands,
    'session-read': copy.chatSummarySessionsRead, 'session-send': copy.chatSummarySessionsSent, 'session-stop': copy.chatSummarySessionsStopped, 'session-list': copy.chatSummarySessionLists,
    mcp: copy.chatSummaryMcpCalls, subagents: copy.chatSummarySubagents, skill: copy.chatSummarySkills, web: copy.chatSummaryWebLookups, image: copy.chatSummaryImages, other: copy.chatSummaryOtherTools,
  };
  const countOf = (kind: PartKind) => (kind === 'thought' ? thoughts.length : kind === 'subagents' ? subagents.length : kind === 'edit' ? new Set(of('edit').map(({ id, arg }) => arg || id)).size : of(kind).length);
  return (Object.keys(words) as PartKind[]).flatMap((kind) => (countOf(kind) === 0 ? [] : [{ kind, words: words[kind](locale, { count: countOf(kind) }) }]));
}
export const runSummary = (run: Run): string => runParts(run).map(({ words }) => words).join(' · ');

/** The lines its edits put and took. */
export function runLines({ calls }: Run): { added: number; removed: number } {
  const rows = calls.flatMap(changeOf);
  return { added: rows.filter(({ sign }) => sign === '+').length, removed: rows.filter(({ sign }) => sign === '-').length };
}

/** What the agent waits on now, by its kind; none for a tool that is of no kind. */
export function chipOf({ calls, subagents }: Run, isWaiting: boolean): { color: ChipColor; words: string; kind?: PartKind } | undefined {
  if (isWaiting) return { color: 'attention', words: copy.sessionStatusNeedsYou(locale) };
  const count = subagents.filter(({ status }) => status === 'running').length;
  if (count > 0) return { color: 'subagents', words: copy.chatChipSubagents(locale, { count }), kind: 'subagents' };
  const call = calls.findLast(({ status }) => status === 'running');
  if (call === undefined) return { color: 'thought', words: copy.chatChipThinking(locale) };
  if (sessionCall(call)) return { color: 'files', words: copy.chatChipSession(locale), kind: stepKind(call) };
  switch (call.kind) {
    case 'read': return { color: 'files', words: copy.chatChipRead(locale), kind: 'read' };
    case 'search': return { color: 'files', words: copy.chatChipSearch(locale), kind: 'search' };
    case 'edit': return { color: 'files', words: copy.chatChipEdit(locale), kind: 'edit' };
    case 'shell': return { color: 'shell', words: copy.chatChipShell(locale), kind: 'shell' };
    case 'mcp': return { color: 'mcp', words: mcpOf(call.tool)?.[0] ?? call.tool, kind: 'mcp' };
    case 'other': return undefined;
  }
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
