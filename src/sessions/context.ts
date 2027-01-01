import type { ConnectedDevice } from '../protocol/messages.ts';

// What Carrier adds to a message before an agent gets it (ADR 0129, docs/message-context.md): the one place that writes it, each kind in a block of its own before the words.
// What a kind means to the agent is in `instructions.ts`. None of it is stored with the message or shown in the chat.

type Named = { id: string; title: string };
export type Context =
  /** The person wrote from another device than `host`, the machine the agent runs on; with no `device`, they are back at it. */
  | { kind: 'device'; device?: ConnectedDevice; host: string }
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
const named = ({ id, title }: Named) => `"${inLine(title)}" (id ${id})`;
/** Only Carrier writes the tag: anywhere else it gets a backslash, so no title, answer or message passes for a block. */
const untagged = (text: string) => text.replace(/<(?=\s*\/?\s*carrier-context)/gi, '<\\');
const answered = (text: string) => (text === '' ? [] : ['<answer>', text.replace(/<\s*\/\s*answer/gi, '<\\/answer'), '</answer>']);

function linesOf(context: Context): string[] {
  switch (context.kind) {
    case 'device': {
      const mine = inLine(context.host);
      if (context.device === undefined) return [`sent_from: ${mine}`, `running_on: ${mine}`, `The person is now at ${mine}, the machine you run on: "here" and "this machine" mean ${mine}, and they see what you open on it.`];
      const { name, os } = context.device;
      const theirs = name === null ? 'that device' : inLine(name);
      return [
        `sent_from: ${name === null ? 'another device (Carrier does not know which)' : `${theirs}${os === null ? '' : ` (${inLine(os)})`}`}`,
        `running_on: ${mine}`,
        // both machines by name: with "sent_from" and "running_on" here, Haiku still opened things on the wrong one
        `The person is at ${theirs}: "here" and "this machine" mean ${theirs}. You run on ${mine}: your commands cannot open, install or change anything on ${theirs}.`,
      ];
    }
    case 'session':
      return [`written_by: the agent of ${'title' in context.from ? `the session ${named(context.from)}` : `a session on another host (id ${context.from.id}, which you cannot reach from here)`}`, 'The person did not write this message.'];
    case 'call':
      return [`written_by: the agent of the voice call ${named(context.from)}`, 'The person asked for this aloud on that call, and its agent wrote it down in its own words. Take it as their request.'];
    case 'ended': {
      const [what, done, task] = context.run ? ['provider_run', 'started', 'task'] : ['session', 'created', 'first task'];
      return [
        `${what}: ${named(context.session)}`,
        ...(context.host === undefined ? [] : [`host: "${inLine(context.host)}"`]),
        `outcome: ${context.finished ? 'finished' : 'stopped without finishing'} its ${task}`,
        `You ${done} it. ${context.answer === '' ? 'It left no answer.' : 'This is what its agent answered, or why it stopped. The person did not write it.'}`,
        ...answered(context.answer),
      ];
    }
    case 'news': {
      const [outcome, below] = {
        needs_you: ['waits for the person', 'They have to answer or allow this, in that session:'],
        ok: ['finished its turn', 'Its last message:'],
        failed: ['stopped with an error', 'The reason:'],
      }[context.outcome] as [string, string];
      return [`session: ${named(context.session)}`, `outcome: ${outcome}`, ...(context.said === '' ? [] : [below, ...answered(context.said)])];
    }
    case 'interrupted':
      return [`not_heard_from: "${inLine(context.unheard)}"`, 'The person talked over you: they did not hear that sentence nor what came after it.'];
    case 'call_start':
      return [
        `speak: ${new Intl.DisplayNames('en', { type: 'language' }).of(context.language)}`,
        ...(context.sessions.length === 0 ? ['sessions: none'] : ['sessions:', ...context.sessions.map((session) => `- ${named(session)}`)]),
        ...(context.before === undefined ? [] : [`call_before: id ${context.before}`]),
        `A voice call starts: greet the person now in one short sentence, without using tools.${context.sessions.length === 0 ? '' : ' The sessions are the person\'s, the most recent first: session_list says how each one is.'}${context.before === undefined ? '' : ' Read the call before only if they speak of something from it.'}`,
      ];
  }
}

/** Whether a text holds a block: what an agent hands back of a message (a title it copied) is not shown with one. */
export const hasContext = (text: string) => /<\s*carrier-context/i.test(text);

/** The message as its agent gets it: a block for each context, then the words. A context that is not there (undefined) adds nothing. */
export const withContext = (text: string, ...contexts: (Context | undefined)[]): string =>
  [...contexts.flatMap((context) => (context === undefined ? [] : [`<carrier-context kind="${context.kind}">\n${untagged(linesOf(context).join('\n'))}\n</carrier-context>`])), untagged(text)].filter((part) => part !== '').join('\n\n');
