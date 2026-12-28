import type { DiffLine } from '../files/diff-pairs.ts';
import { field } from './feed/calls.ts';
import type { Call, ToolKind } from './feed/rows.ts';

// What a call was, told apart further than its kind: Carrier's own tools on other sessions, a skill, the web, an image, and the change an edit made.

const own = 'mcp__carrier-sessions__session_';
export type SessionAction = 'read' | 'send' | 'stop' | 'list';
/** A call that looks at or acts on another session; a read of the session itself is one like any other. */
export type SessionCall = { does: SessionAction; id?: string; message?: string };
export function sessionCall({ tool, arg }: Pick<Call, 'tool' | 'arg'>): SessionCall | undefined {
  if (tool.startsWith(own) === false) return undefined;
  const does = tool.slice(own.length);
  if (does === 'list') return { does };
  const id = field('sessionId', arg);
  if (id === undefined || (does !== 'read' && does !== 'send' && does !== 'stop')) return undefined;
  return { does, id, ...(does === 'send' && { message: field('message', arg) }) };
}

export type StepKind = ToolKind | `session-${SessionAction}` | 'skill' | 'web' | 'image';
const others: Record<string, StepKind> = { Skill: 'skill', WebSearch: 'web', WebFetch: 'web', search_web: 'web', read_url_content: 'web', ImageView: 'image', ImageGeneration: 'image', generate_image: 'image' };
export function stepKind(call: Call): StepKind {
  const session = call.kind === 'mcp' ? sessionCall(call) : undefined;
  if (session) return `session-${session.does}`;
  return call.kind === 'other' ? (others[call.tool] ?? 'other') : call.kind;
}

/** The lines an edit put and took; none when what it answered is only words. */
export function changeOf({ kind, output }: Pick<Call, 'kind' | 'output'>): DiffLine[] {
  if (kind !== 'edit') return [];
  const rows = output.map((line): DiffLine => {
    if (/^(\+\+\+|---|@@)/.test(line)) return { sign: '@', text: line };
    return line.startsWith('+') || line.startsWith('-') ? { sign: line[0] as '+' | '-', text: line.slice(1) } : { sign: ' ', text: line };
  });
  return rows.some(({ sign }) => sign === '+' || sign === '-') ? rows : [];
}

export type Said = { mine: boolean; text: string };
export type Listed = { title?: string; state?: string };
/** What a call on another session brought: the messages of a read, the sessions of a list. */
export function broughtBy({ output, status }: Pick<Call, 'output' | 'status'>, { does }: SessionCall): { said: Said[] } | { listed: Listed[] } | undefined {
  if (status !== 'ok' || (does !== 'read' && does !== 'list')) return undefined;
  try {
    const reply = JSON.parse(output.join('\n')) as { events?: { kind?: string; text?: string }[]; sessions?: { title?: string | null; state?: string }[] };
    if (does === 'list') return Array.isArray(reply.sessions) ? { listed: reply.sessions.map(({ title, state }) => ({ title: title ?? undefined, state })) } : undefined;
    return Array.isArray(reply.events) ? { said: reply.events.filter(({ kind }) => kind === 'user' || kind === 'assistant').map(({ kind, text = '' }) => ({ mine: kind === 'user', text })) } : undefined;
  } catch {
    return undefined; // the host cut it
  }
}
