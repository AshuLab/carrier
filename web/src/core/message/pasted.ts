// A long text pasted into a message goes in it as a fenced block marked `pasted`, where it was pasted, and is shown as a card (`src/sessions/transcript.ts` reads the same block).

/** A paste with more characters than this is not typed in. */
export const LONG_PASTE = 2000;

export type MessagePart = { part: 'typed'; text: string } | { part: 'pasted'; text: string } | { part: 'code'; text: string; language?: string };

const fenced = /^(`{3,})([^\n`]*)\n(?:([^]*?)\n)?\1$/gm;
const longestRun = (text: string) => Math.max(0, ...(text.match(/`+/g) ?? []).map(({ length }) => length));

/** The message in the order it was written: what was typed, the texts pasted and the blocks of code. */
export function messageParts(message: string): MessagePart[] {
  const parts: MessagePart[] = [];
  const type = (text: string) => void (text.trim() !== '' && parts.push({ part: 'typed', text: text.trim() }));
  let from = 0;
  for (const found of message.matchAll(fenced)) {
    const [whole, , word = '', text = ''] = found;
    type(message.slice(from, found.index));
    parts.push(word === 'pasted' ? { part: 'pasted', text } : { part: 'code', text, ...(word.trim() !== '' && { language: word.trim() }) });
    from = found.index + whole.length;
  }
  type(message.slice(from));
  return parts;
}

/** The message without the texts pasted into it. */
export const withoutPastes = (message: string) => message.replace(fenced, (whole, _fence, word) => (word === 'pasted' ? '' : whole)).trim();

/** Puts a pasted text over the selection: as it is, or as a block of its own lines when it is long and not inside a block of code. */
export function putPaste(text: string, { start, end }: { start: number; end: number }, pasted: string): { text: string; cursor: number } {
  const [before, after] = [text.slice(0, start), text.slice(end)];
  const inCode = [...text.matchAll(fenced)].some(({ index, 0: whole }) => index < start && end < index + whole.length);
  if (pasted.length <= LONG_PASTE || inCode) return { text: before + pasted + after, cursor: start + pasted.length };
  const fence = '`'.repeat(Math.max(3, longestRun(pasted) + 1));
  const head = `${before}${before === '' || before.endsWith('\n') ? '' : '\n'}${fence}pasted\n${pasted.replace(/^\n+|\n+$/g, '')}\n${fence}\n`;
  return { text: head + after.replace(/^\n/, ''), cursor: head.length };
}
