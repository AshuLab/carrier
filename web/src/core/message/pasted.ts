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

/** Puts a pasted text over the selection: as it is, or as a block of its own lines when it is long. Inside a block of code it is more code, whose fences grow when the text has as many backticks. */
export function putPaste(text: string, { start, end }: { start: number; end: number }, pasted: string): { text: string; cursor: number } {
  const [before, after] = [text.slice(0, start), text.slice(end)];
  const block = [...text.matchAll(fenced)].find(({ index, 0: whole, 1: marks = '' }) => index + marks.length <= start && end <= index + whole.length - marks.length);
  if (block !== undefined && longestRun(pasted) >= block[1]!.length) {
    const [from, to, old] = [block.index, block.index + block[0].length, block[1]!.length];
    const marks = '`'.repeat(longestRun(pasted) + 1);
    const code = marks + text.slice(from + old, start) + pasted;
    return { text: text.slice(0, from) + code + text.slice(end, to - old) + marks + text.slice(to), cursor: from + code.length };
  }
  if (pasted.length <= LONG_PASTE || block !== undefined) return { text: before + pasted + after, cursor: start + pasted.length };
  const fence = '`'.repeat(Math.max(3, longestRun(pasted) + 1));
  const head = `${before}${before === '' || before.endsWith('\n') ? '' : '\n'}${fence}pasted\n${pasted.replace(/^\n+|\n+$/g, '')}\n${fence}\n`;
  return { text: head + after.replace(/^\n/, ''), cursor: head.length };
}
