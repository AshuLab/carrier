import type { ChatCommand, Reference } from '../../../../src/client/connection/protocol.ts';
import { codeSpans } from './code-spans.ts';

export type SentPiece = { text: string } | { code: string } | { command: ChatCommand } | { reference: Reference };

/** A sent message in its words and what it names: the commands of the session, and the sessions and agents that were picked. What is in a code span is only code. */
export function sentPieces(message: string, commands: ChatCommand[], picked: Reference[]): SentPiece[] {
  const byName = new Map(commands.map((command) => [`/${command.name}`, command]));
  const longestFirst = picked.toSorted((a, b) => b.token.length - a.token.length); // the name of one can begin another's
  return codeSpans(message).flatMap((part) => (part.code ? [{ code: part.text }] : split(part.text, longestFirst, byName)));
}

function split(text: string, references: Reference[], byName: Map<string, ChatCommand>): SentPiece[] {
  const [first, ...others] = references;
  if (first) {
    const words = text.split(new RegExp(`(?<!\\S)${RegExp.escape(first.token)}(?![\\p{L}\\p{N}])`, 'u'));
    return words.flatMap((part, at) => [...(at > 0 ? [{ reference: first }] : []), ...split(part, others, byName)]);
  }
  const pieces: SentPiece[] = [];
  for (const word of text.split(/(\s+)/)) {
    const command = byName.get(word);
    const last = pieces.at(-1);
    if (command) pieces.push({ command });
    else if (last && 'text' in last) last.text += word;
    else if (word !== '') pieces.push({ text: word });
  }
  return pieces;
}
