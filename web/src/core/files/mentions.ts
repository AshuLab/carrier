// The names in what an agent wrote that can be files, to ask the host about: the rule of the Mac app's `fileMentions`. What is not there has no link, so here no list of extensions is needed.

const fenced = /^(`{3,})[^\n]*\n[^]*?^\1`*[ \t]*$/gm;
const address = /\b[a-z][a-z+.-]*:\/\/\S+/gi;
const token = /(?<![\w@~.+/-])([\w@~.+/\-[\]]+)(:\d+(?:[:-]\d+)?)?/g;
const bareNames = new Set(['LICENSE', 'Dockerfile', 'Makefile', 'CODEOWNERS', '.gitignore', '.gitattributes', '.env', '.zshrc', '.bashrc', 'yarn.lock', 'Cargo.lock', 'Gemfile.lock']);
/** Alone, `self.lock` and `process.env` are code. */
const codeLike = new Set(['env', 'lock', 'command']);

function namesFile(path: string): boolean {
  const name = path.split('/').at(-1)!;
  if (bareNames.has(name)) return true;
  const ending = /^.+\.([a-z][a-z0-9]{0,9})$/i.exec(name)?.[1]?.toLowerCase();
  if (ending === undefined) return false;
  return path.includes('/') || (codeLike.has(ending) === false && (ending === 'js' && /^[A-Z]/.test(name)) === false); // Node.js is not a file
}
const namesFolder = (path: string) => path.endsWith('/') && /\p{L}/u.test(path);

function namesIn(text: string, isWhole: boolean): string[] {
  return [...text.matchAll(token)].flatMap((found) => {
    const [all, written = '', line = ''] = found;
    if ((isWhole && all !== text) || text[found.index + all.length] === '(') return []; // `res.json()` calls something
    const path = written.replace(/\.+$/, ''); // the full stop of the sentence
    return namesFile(path) || (isWhole && namesFolder(path)) ? [path + (path === written ? line : '')] : [];
  });
}

/** Each name once, with the `:line` after it. A folder counts only in a code span, which has to be the name and nothing else. */
export function fileMentions(text: string): string[] {
  const prose = text.replace(fenced, '');
  const spans = [...prose.matchAll(/`([^`\n]+)`/g)].flatMap(([, span = '']) => namesIn(span, true));
  return [...new Set([...spans, ...namesIn(prose.replace(/`[^`\n]+`/g, ' ').replace(address, ' '), false)])];
}
