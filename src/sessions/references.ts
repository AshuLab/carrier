import { z } from 'zod';

// What a message of the person names beside its words: another session, an agent or another host, each after an `@`. The app sends it as data, with the token
// it wrote in the text, and the host never parses one out of the words (docs/specs/sessions-an-agent-can-reach.md).

const token = z.string().min(2).max(300);
const name = z.string().min(1).max(100);
export const references = z
  .array(
    z.discriminatedUnion('kind', [
      z.strictObject({ kind: z.literal('session'), token, sessionId: name }),
      z.strictObject({ kind: z.literal('agent'), token, agent: name, model: name.optional(), effort: name.optional() }),
      // another host by the id its server says of itself (the app's own id means nothing here); its name is as long as `allowHost` takes
      z.strictObject({ kind: z.literal('host'), token, serverId: z.guid(), name: z.string().min(1).max(200) }),
    ]),
  )
  .max(20);
export type Reference = z.infer<typeof references>[number];

const escaped = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * The message as the agent gets it: each token replaced by words that say what it names, with no leading `@`, so that no harness reads one as a file
 * mention or a shortcut of its own. One pass, longest token first: neither a title nor a token that begins like another is replaced twice.
 */
export function wordsFor(text: string, refs: Reference[], titleOf: (sessionId: string) => string): string {
  if (refs.length === 0) return text;
  const longest = [...refs].sort((a, b) => b.token.length - a.token.length);
  // where the app finds a tag: at the start of a word, and with no letter or digit right after it
  return text.replace(new RegExp(`(?<!\\S)(?:${longest.map((ref) => escaped(ref.token)).join('|')})(?![\\p{L}\\p{N}])`, 'gu'), (found) => {
    const ref = longest.find((candidate) => candidate.token === found)!;
    if (ref.kind === 'session') return `the session "${titleOf(ref.sessionId)}" (id ${ref.sessionId})`;
    if (ref.kind === 'host') return `the host "${ref.name}" (id ${ref.serverId})`;
    const chosen = [ref.model !== undefined && `model ${ref.model}`, ref.effort !== undefined && `effort ${ref.effort}`].filter((part) => part !== false);
    return `the agent "${ref.agent}"${chosen.length === 0 ? '' : ` (${chosen.join(', ')})`}`;
  });
}
