/** What a recognizer heard: words that may still change after the ones that will not, or words that are done. */
export type Heard = { firm: string; tentative: string } | { final: string };
/** Places in a text, the end out. */
export type Range = { from: number; to: number };

/**
 * The text a dictation writes, apart from the box it writes in: a partial replaces the one before it, a final one replaces it and closes it, and nothing outside is touched.
 * The person can write meanwhile: a change before what is being written moves it, one after leaves it, and one inside ends the writing, so what they did is never written over.
 */
export function tentativeText(caret: number, text: string) {
  let start = caret;
  let length = 0;
  let firm = 0;
  /** Where all that was written begins. */
  let first: number | undefined;
  /** The box as this left it, to find what the person changed since. */
  let known = text;
  let lost = false;

  const follow = (now: string) => {
    if (now === known) return;
    const shortest = Math.min(known.length, now.length);
    let before = 0;
    while (before < shortest && known[before] === now[before]) before += 1;
    let after = 0;
    while (after < shortest - before && known[known.length - 1 - after] === now[now.length - 1 - after]) after += 1;
    if (known.length - after <= start) {
      start += now.length - known.length;
      if (first !== undefined) first += now.length - known.length;
    } else if (before < start + length) {
      lost = true;
      [length, firm] = [0, 0];
    }
    known = now;
  };
  /** The first words are set apart from what is before them, unless they begin with the mark that ends a phrase. */
  const needsSpace = (heard: string, from: number, now: string) => from > 0 && /^[^\s.,;:!?)…]/.test(heard) && /\S/.test(now[from - 1]!);

  return {
    /** The box with what was heard in it and where the caret goes; undefined when it writes nothing any more. */
    apply: (heard: Heard, now: string, caretNow: number): { text: string; caret: number } | undefined => {
      follow(now);
      if (lost) return undefined;
      const words = 'final' in heard ? heard.final : heard.firm + heard.tentative;
      const from = Math.min(Math.max(start, 0), now.length);
      const to = Math.min(from + length, now.length);
      const lead = length === 0 && needsSpace(words, from, now) ? ' ' : '';
      const begins = from + lead.length;
      const end = begins + words.length;
      if (words !== '') first ??= begins;
      [start, length, firm] = 'final' in heard ? [end, 0, 0] : [begins, words.length, heard.firm.length];
      known = now.slice(0, from) + lead + words + now.slice(to);
      return { text: known, caret: caretNow < to ? (caretNow > from ? end : caretNow) : caretNow + end - to };
    },
    /** What is there stays as it is. */
    close: () => {
      start += length;
      [length, firm] = [0, 0];
    },
    /** The words that may still change, which are drawn as such. */
    tentative: (): Range | undefined => (length > firm ? { from: start + firm, to: start + length } : undefined),
    /** All that was written, once it is closed; undefined when there is none or the person changed it. */
    written: (now: string): Range | undefined => {
      follow(now);
      return first === undefined || length > 0 || lost || first >= start ? undefined : { from: first, to: start };
    },
  };
}
