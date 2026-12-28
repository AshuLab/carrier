/** A message of the person as its words and its `code spans`, which are the only thing of Markdown that is read in it. */
export const codeSpans = (text: string): { code: boolean; text: string }[] =>
  text.split(/`([^`\n]+)`/).map((part, at) => ({ code: at % 2 === 1, text: part })).filter((part) => part.text !== '');
