import { fold } from '../../../../src/client/base/fold.ts';

/** A text in pieces, with the ones that are what was looked for marked. */
export function marked(text: string, words: string): { text: string; isFound: boolean }[] {
  const letters = [...text];
  const folded = letters.map(fold);
  const wanted = fold(words);
  const pieces: { text: string; isFound: boolean }[] = [];
  const add = (piece: string, isFound: boolean) => {
    const last = pieces.at(-1);
    if (last?.isFound === isFound) last.text += piece;
    else pieces.push({ text: piece, isFound });
  };
  for (let at = 0; at < letters.length; at += 1) {
    let end = at;
    let read = '';
    while (wanted !== '' && end < letters.length && read.length < wanted.length) read += folded[end++];
    const isFound = wanted !== '' && read === wanted;
    add(isFound ? letters.slice(at, end).join('') : letters[at]!, isFound);
    if (isFound) at = end - 1;
  }
  return pieces;
}
