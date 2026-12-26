// How what is typed finds a name, the same as the Mac's (`apple/Sources/CarrierCore/Palette/PaletteMatch.swift`).

const fold = (text: string) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
const LEAST_LETTERS = 3;

/** How well a word is in a text: 3 at its start, 2 at the start of a word, 1 inside one, 0 for its letters in order and close; undefined when it is not. */
function scoreOf(word: string, text: string): number | undefined {
  const at = text.indexOf(word);
  if (at === 0) return 3;
  if (at > 0) return /[\p{L}\p{N}]/u.test(text[at - 1]!) ? 1 : 2;
  if (word.length < LEAST_LETTERS) return undefined;
  for (let start = text.indexOf(word[0]!); start >= 0; start = text.indexOf(word[0]!, start + 1)) {
    let end = start;
    for (const letter of word.slice(1)) {
      end = text.indexOf(letter, end + 1);
      if (end < 0) return undefined; // from further on there are fewer letters still
    }
    if (end - start <= word.length * 2) return 0;
  }
  return undefined;
}

/** The ones every word is in, the best first and, of two as good, the one that came first. All of them when nothing is typed. */
export function narrowed<Item>(items: Item[], typed: string, textsOf: (item: Item) => string[]): Item[] {
  const words = fold(typed).split(/\s+/).filter(Boolean);
  if (words.length === 0) return items;
  const scored = items.flatMap((item) => {
    const texts = textsOf(item).map(fold);
    const scores = words.map((word) => Math.max(...texts.map((text) => scoreOf(word, text) ?? -1)));
    return scores.includes(-1) ? [] : [{ item, score: scores.reduce((sum, score) => sum + score, 0) }];
  });
  return scored.sort((one, other) => other.score - one.score).map(({ item }) => item);
}
