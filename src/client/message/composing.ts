import type { ChatCommand, Reference, SessionSummary } from '../connection/protocol.ts';
import { messageWith, splitMessage } from './attachments.ts';

// The rules of the words in a message box: `/` names a command, `@` names a session or an agent, and lines that begin with `>` quote.

/** A stretch of the text, from `start` to before `end`. */
export type Word = { start: number; end: number; query: string };

/** The word the cursor is in when it begins with `sign`, with what is typed of it up to the cursor. */
export function wordAt(text: string, cursor: number, sign: '/' | '@'): Word | undefined {
  const start = cursor - (/\S*$/.exec(text.slice(0, cursor))?.[0].length ?? 0);
  const end = cursor + (/^\S*/.exec(text.slice(cursor))?.[0].length ?? 0);
  const query = text.slice(start + 1, cursor);
  if (start === cursor || text[start] !== sign || (sign === '/' && query.includes('/'))) return undefined; // a second slash makes it a path
  return { start, end, query };
}

/** The text with `name` in the place of the word, and where the cursor goes: after the space that follows it. */
export function putWord(text: string, { start, end }: Word, name: string): { text: string; cursor: number } {
  const rest = text.slice(end);
  return { text: `${text.slice(0, start)}${name}${rest.startsWith(' ') ? '' : ' '}${rest}`, cursor: start + name.length + 1 };
}

/** The commands to offer for what is typed: skills first, then by how well the name matches, then by the description. */
export function commandMatches(commands: ChatCommand[], query: string): ChatCommand[] {
  const needle = query.toLowerCase();
  const rank = ({ name, description }: ChatCommand) => (name.toLowerCase().startsWith(needle) ? 0 : name.toLowerCase().includes(needle) ? 1 : description.toLowerCase().includes(needle) ? 2 : 3);
  return commands
    .map((command) => ({ command, rank: rank(command) }))
    .filter((found) => found.rank < 3)
    .sort((a, b) => Number(a.command.kind !== 'skill') - Number(b.command.kind !== 'skill') || a.rank - b.rank)
    .map(({ command }) => command);
}

/** The command a message invokes: the one it begins with, with what follows its name. */
export function invokedCommand(message: string, commands: ChatCommand[]): { command: ChatCommand; args: string } | undefined {
  const [, name, args = ''] = /^\/(\S+)([^]*)$/.exec(message.trim()) ?? [];
  const command = commands.find((candidate) => candidate.name === name);
  return command && { command, args: args.trim() };
}

/** The sessions to offer for what is typed after `@`: those of the same folder first, then the latest used. */
export function sessionMatches<Session extends SessionSummary>(sessions: Session[], query: string, { current, folder }: { current?: string; folder?: string } = {}): Session[] {
  const needle = query.toLowerCase();
  const here = (session: SessionSummary) => Number(('base' in session.workspace ? session.workspace.base : session.folder) === folder);
  return sessions
    .filter(({ id, title, archived, parentSessionId }) => id !== current && !archived && parentSessionId === null && ((title ?? '').toLowerCase().includes(needle) || id.toLowerCase().startsWith(needle)))
    .sort((a, b) => here(b) - here(a) || b.lastActiveAt - a.lastActiveAt);
}

/** Whether an agent can give work to another and take it: the host refuses the ones with no permission levels (`isScaleHarness` in `src/sessions/levels.ts`). */
export const sharesWork = ({ harness, found }: { harness: string; found: boolean }) => found && ['claude', 'codex'].includes(harness);

/** The agents to offer for what is typed after `@`. */
export const agentMatches = <Agent extends { name: string; harness: string; found: boolean }>(agents: Agent[], query: string): Agent[] =>
  agents.filter((agent) => sharesWork(agent) && agent.name.toLowerCase().includes(query.toLowerCase()));

const targetOf = (reference: Reference) => (reference.kind === 'session' ? reference.sessionId : reference.agent);

/** The words that name a session or an agent in the text; two with one name are told apart by the beginning of their id. */
export function tokenFor(name: string, target: string, picked: Reference[]): string {
  const token = `@${name.replaceAll('\n', ' ').slice(0, 250)}`;
  return picked.some((other) => other.token === token && targetOf(other) !== target) ? `${token} (${target.slice(0, 4)})` : token;
}

const escaped = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** The picked sessions and agents that the message still names, each once, found as the host finds them (`src/sessions/references.ts`). */
export function referencesIn(message: string, picked: Reference[]): Reference[] {
  if (picked.length === 0) return [];
  const byToken = new Map(picked.map((reference) => [reference.token, reference]));
  const longest = [...byToken.keys()].sort((a, b) => b.length - a.length).map(escaped);
  const found = message.match(new RegExp(`(?<!\\S)(?:${longest.join('|')})(?![\\p{L}\\p{N}])`, 'gu')) ?? [];
  return [...new Set(found)].flatMap((token) => byToken.get(token) ?? []);
}

const QUOTE_LIMIT = 4000;
/** What a quote of a whole message keeps of it. */
const WHOLE_MESSAGE_QUOTE = 600;

export function cutQuote(quote: string, limit = QUOTE_LIMIT): string {
  const whole = quote.trim();
  if (whole.length <= limit) return whole;
  const head = whole.slice(0, limit);
  const at = Math.max(head.lastIndexOf(' '), head.lastIndexOf('\n'));
  return `${at < 0 ? head : head.slice(0, at)}…`;
}

export function quoted(quote: string | undefined, reply: string): string {
  if (quote === undefined || quote.trim() === '') return reply;
  const lines = cutQuote(quote).split('\n').map((line) => (line === '' ? '>' : `> ${line}`));
  return `${lines.join('\n')}\n\n${reply}`;
}

/** A sent message in what it quotes and what it says. */
export function splitQuote(message: string): { quote?: string; rest: string } {
  const lines = message.split('\n');
  const taken = lines.findIndex((line) => line.startsWith('>') === false);
  const rest = taken < 1 ? '' : lines.slice(taken).join('\n').trim();
  return rest === '' ? { rest: message } : { quote: lines.slice(0, taken).map((line) => line.replace(/^> ?/, '')).join('\n'), rest };
}

/** A message that goes back to a box: what it quotes is over the text again and not in it. */
export function unquoted(message: string): { text: string; quote?: string } {
  const { quote, rest } = splitQuote(message);
  return { text: rest, quote };
}

/** What quoting a whole message quotes: what it says and not what it quoted, cut. */
export const quoteOf = (message: string) => cutQuote(splitQuote(message).rest, WHOLE_MESSAGE_QUOTE);

/** Two messages that wait to be sent, as one: their words, then the files of both. */
export function joined(first: string, second: string): string {
  const parts = [splitMessage(first), splitMessage(second)];
  return messageWith(parts.map(({ text }) => text).filter(Boolean).join('\n\n'), parts.flatMap(({ files }) => files));
}

export type WhileWorking = 'steer' | 'queue' | 'interrupt';
export type SendAction = 'send' | WhileWorking | 'stop';

/** What the button of the box does now. A command cannot join a turn, and nothing can while an approval waits. */
export function sendAction(now: { written: boolean; busy: boolean; background: boolean; approval: boolean; command: boolean; canSteer: boolean }, whileWorking: WhileWorking): SendAction {
  if (now.written === false) return now.busy || now.background ? 'stop' : 'send';
  if (now.approval) return 'queue';
  if (now.busy === false) return 'send';
  return whileWorking === 'steer' && (now.command || now.canSteer === false) ? 'queue' : whileWorking;
}
