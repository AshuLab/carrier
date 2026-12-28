// Where a quote came from. A message has only its words, so they are looked for as the eye reads them: by their letters and digits, since the page draws other marks around them.

type Key = { letters: string; /** Where each unit of `letters` was. */ at: number[] };

function keyOf(text: string): Key {
  const key: Key = { letters: '', at: [] };
  for (const { 0: letter, index } of text.matchAll(/[\p{Alphabetic}\p{Nd}]/gu)) {
    key.letters += letter;
    for (let unit = 0; unit < letter.length; unit += 1) key.at.push(index + unit);
  }
  return key;
}

const LONG = 80;
const PIECE = 40;
/** From this many letters a quote can begin or end inside a word, as a selection does; a shorter one is whole words. */
const INSIDE_WORDS = 12;

function whole(wanted: string, { letters, at }: Key): number {
  for (let from = letters.indexOf(wanted); from >= 0; from = letters.indexOf(wanted, from + 1)) {
    const after = from + wanted.length;
    const isInside = (from > 0 && at[from - 1] === at[from]! - 1) || at[after] === at[after - 1]! + 1;
    if (wanted.length >= INSIDE_WORDS || isInside === false) return from;
  }
  return -1;
}

/** Where the quote is in the text, from `start` to before `end`. One that was cut is found by its beginning, and a long one that is not there word by word by its two ends. */
export function findQuote(quote: string, text: string): { start: number; end: number } | undefined {
  const isCut = quote.trim().endsWith('…');
  const [{ letters: wanted }, held] = [keyOf(quote), keyOf(text)];
  if (wanted === '') return undefined;
  let from = whole(wanted, held);
  let to = from + wanted.length;
  if (from < 0) {
    if (wanted.length <= LONG) return undefined;
    from = held.letters.indexOf(wanted.slice(0, PIECE));
    if (from < 0) return undefined;
    const tail = isCut ? -1 : held.letters.indexOf(wanted.slice(-PIECE), from);
    to = tail < 0 ? Math.min(held.letters.length, from + wanted.length) : tail + PIECE;
  }
  return { start: held.at[from]!, end: held.at[to - 1]! + 1 };
}
