import * as copy from '../../core/copy/copy.generated.ts';
import type { Call, Row, Thought } from '../../core/chat/feed/rows.ts';

// What a run of tools says, as the Mac app does (`apple/Sources/CarrierCore/Chat/ChatToolGroups.swift`).

const locale = navigator.language;
type Run = Pick<Row<'tools'>, 'calls' | 'thoughts' | 'subagents' | 'erred' | 'since'>;
export type Step = { thought: Thought } | { call: Call };

/** `mcp__linear__create_issue` is `create_issue` on `linear`. */
const mcpOf = (tool: string) => /^mcp__(.+?)__(.+)$/.exec(tool)?.slice(1) as [string, string] | undefined;
export const callLabel = ({ tool }: Call) => mcpOf(tool)?.[1] ?? (tool || copy.chatToolUnnamed(locale));
export const callSubject = ({ tool, arg }: Call) => mcpOf(tool)?.[0] ?? arg;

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
  const of = (kind: Call['kind']) => calls.filter((call) => call.kind === kind);
  const parts: [number, (locale: string, args: { count: number }) => string][] = [
    [thoughts.length, copy.chatSummaryThoughts], [of('read').length, copy.chatSummaryFilesRead], [of('search').length, copy.chatSummarySearches],
    [new Set(of('edit').map(({ id, arg }) => arg || id)).size, copy.chatSummaryFilesChanged], [of('shell').length, copy.chatSummaryCommands], [of('mcp').length, copy.chatSummaryMcpCalls],
    [subagents.length, copy.chatSummarySubagents], [of('other').length, copy.chatSummaryOtherTools],
  ];
  return parts.flatMap(([count, words]) => (count === 0 ? [] : [words(locale, { count })])).join(' · ');
}

/** What the agent does now. */
export function doingWords({ calls, subagents }: Run): string {
  if (subagents.some(({ status }) => status === 'running')) return copy.chatGroupWaitingForThem(locale);
  const call = calls.findLast(({ status }) => status === 'running');
  if (call === undefined) return copy.chatToolThinking(locale);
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
