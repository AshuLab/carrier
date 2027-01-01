import type { ConnectedDevice } from '../protocol/messages.ts';

// What Carrier adds to a message before an agent gets it (ADR 0129, docs/message-context.md): the one place that writes it, each kind in a block of its own before the words.
// What a kind means to the agent is in `instructions.ts`. None of it is stored with the message or shown in the chat.

type Named = { id: string; title: string };
export type Context =
  /** The person wrote from another device than `host`, the machine the agent runs on. */
  | { kind: 'device'; device: ConnectedDevice; host: string }
  /** The agent of another session wrote the message; one of another host has no title here. */
  | { kind: 'session'; from: Named | { id: string } }
  /** The agent of a voice call passes on what the person just asked for aloud. */
  | { kind: 'call'; from: Named }
  /** A session or a provider run this one started ended its task. */
  | { kind: 'ended'; session: Named; run: boolean; host?: string; finished: boolean; answer: string }
  /** In a voice call: how another session's turn ended, or what it waits for. */
  | { kind: 'news'; session: Named; outcome: 'needs_you' | 'ok' | 'failed'; said: string }
  /** In a voice call: the person talked over the agent and did not hear from `unheard` on. */
  | { kind: 'interrupted'; unheard: string }
  /** A voice call starts. */
  | { kind: 'call_start'; language: string; sessions: Named[]; before?: string };

/** Words of somebody else in a line of a block: they cannot end the line or close their quotes. */
const inLine = (words: string) => words.replace(/"/g, '').replace(/[\s\p{C}]+/gu, ' ').trim();
const named = (session: Named | { id: string }) => ('title' in session ? `"${inLine(session.title)}" (id ${session.id})` : `on another host (id ${session.id}, which is not on this host)`);
/** Only Carrier writes the tag: anywhere else it gets a backslash, so no title, answer or message passes for a block. */
const untagged = (text: string) => text.replace(/<(?=\s*\/?\s*carrier-context)/gi, '<\\');
const answered = (text: string) => (text === '' ? [] : ['<answer>', text.replace(/<\s*\/\s*answer/gi, '<\\/answer'), '</answer>']);

function linesOf(context: Context): string[] {
  switch (context.kind) {
    case 'device': {
      const { name, os } = context.device;
      return [`sent_from: ${name === null ? 'another device, Carrier does not know which' : `${inLine(name)}${os === null ? '' : ` (${inLine(os)})`}`}, where the person is: "here" and "this machine" are that one`, `running_on: ${inLine(context.host)}, where you and your commands run and whose screen the person does not see`];
    }
    case 'session':
      return [`written_by: the agent of the session ${named(context.from)}, not the person`];
    case 'call':
      return [`written_by: the agent of the voice call ${named(context.from)}, in its own words`, 'asked_by: the person, aloud, on that call'];
    case 'ended':
      return [
        `${context.run ? 'provider_run' : 'session'}: ${named(context.session)}${context.host === undefined ? '' : `, on the host "${inLine(context.host)}"`}, which you ${context.run ? 'started' : 'created'}`,
        `outcome: ${context.finished ? 'finished' : 'stopped without finishing'} its ${context.run ? 'task' : 'first task'}`,
        ...answered(context.answer),
      ];
    case 'news':
      return [
        `session: ${named(context.session)}`,
        `outcome: ${{ needs_you: 'waits for the person, who has to answer or allow in that session what stands below', ok: 'finished its turn, with the last message below', failed: 'stopped with an error, for the reason below' }[context.outcome]}`,
        ...answered(context.said),
      ];
    case 'interrupted':
      return [`not_heard_from: "${inLine(context.unheard)}"`];
    case 'call_start':
      return [
        `speak: ${new Intl.DisplayNames('en', { type: 'language' }).of(context.language)}`,
        ...(context.sessions.length === 0 ? ['sessions: none'] : ['sessions, the most recent first (session_list says how each one is):', ...context.sessions.map((session) => `- ${named(session)}`)]),
        ...(context.before === undefined ? [] : [`call_before: the session with id ${context.before}; read it only if the person speaks of something from it`]),
      ];
  }
}

/** The message as its agent gets it: a block for each context, then the words. A context that is not there (undefined) adds nothing. */
export const withContext = (text: string, ...contexts: (Context | undefined)[]): string =>
  [...contexts.flatMap((context) => (context === undefined ? [] : [`<carrier-context kind="${context.kind}">\n${untagged(linesOf(context).join('\n'))}\n</carrier-context>`])), untagged(text)].filter((part) => part !== '').join('\n\n');
