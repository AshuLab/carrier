const marks: [RegExp, string][] = [
  [/```[^]*?(```|$)/g, ' '], [/!?\[([^\]]*)\]\([^)]*\)/g, '$1'], [/https?:\/\/\S+/g, ' '], [/^\s*(#{1,6}|[-*+>]|\|)\s+/gm, ''], [/[*`|]|__/g, ''], [/\s+/g, ' '],
];
/** Markdown as a person would read it aloud: no code blocks, no marks, a link by its words. */
const plain = (text: string) => marks.reduce((words, [mark, put]) => words.replace(mark, put), text).trim();

/** Cuts an answer that is still being written into sentences to say aloud, each given once; with `done`, also what is left without a full stop. */
export function spokenText() {
  let taken = 0;
  return (text: string, done: boolean): string[] => {
    const sentences: string[] = [];
    for (let at = taken; at < text.length; at++) {
      const isLast = at === text.length - 1;
      const ends = text[at] === '\n' || ('.!?…:'.includes(text[at]!) && isLast === false && /\s/.test(text[at + 1]!));
      if (ends === false && (isLast && done) === false) continue;
      const raw = text.slice(taken, at + 1);
      if ((isLast && done) === false && raw.split('```').length % 2 === 0) continue; // a code block is not cut until it closes
      const words = plain(raw);
      if (/[\p{L}\p{N}]/u.test(words)) sentences.push(words);
      taken = at + 1;
    }
    return sentences;
  };
}
