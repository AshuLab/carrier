import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';

const files = readdirSync(import.meta.dirname, { recursive: true, encoding: 'utf8' }).filter((path) => /(?<!\.generated)\.tsx?$/.test(path));
const textOf = (path: string) => readFileSync(join(import.meta.dirname, path), 'utf8');
/** What the page shares with the services of Carrier: the part of `core` that is in `src/client`, held to the same rules. */
const shared = join('..', '..', 'src', 'client');
const core = [
  ...files.filter((path) => path.startsWith('core/')),
  ...readdirSync(join(import.meta.dirname, shared), { recursive: true, encoding: 'utf8' }).filter((path) => /(?<!\.generated)\.ts$/.test(path)).map((path) => join(shared, path)),
];

test('no file has more than 400 lines, but the ones shadcn writes', () => {
  expect([...files, ...core].filter((path) => path.startsWith('components/ui/') === false && textOf(path).split('\n').length > 401)).toEqual([]);
});

test('a screen takes its empty states and its notices from the shared pieces', () => {
  expect(files.filter((path) => path.startsWith('features/') && /components\/ui\/(empty|alert)'/.test(textOf(path)))).toEqual([]);
});

test('a screen draws nothing again that shadcn has', () => {
  // an inline file name in a text, a hidden field for files and the color picker of the system have no component
  const allowed = /render=\{<(button|label)\b|<input[^>]* type="(file|color)"|href\.startsWith\(FILE\)/;
  const again = files.filter((path) => /^(features|components)\//.test(path) && path.startsWith('components/ui/') === false)
    .flatMap((path) => textOf(path).split('\n').filter((line) => /<(button|input|select|textarea|details|dialog|table|progress|hr)\b/.test(line) && allowed.test(line) === false).map((line) => `${path}: ${line.trim().slice(0, 80)}`));
  expect(again).toEqual([]);
});

test('the shape of a button and the search are in one place', () => {
  const again = files.filter((path) => /^(features|components)\//.test(path) && /^components\/(ui\/|SearchField)/.test(path) === false)
    .flatMap((path) => textOf(path).split('\n').filter((line) => /<(Button|InputGroupButton)\b[^>]*rounded-full|type="search"/.test(line)).map((line) => `${path}: ${line.trim().slice(0, 80)}`));
  expect(again).toEqual([]);
});

test('every icon comes in the two sets the person can choose', () => {
  expect(files.filter((path) => path !== 'components/icons.tsx' && /from ["'](lucide-react|@tabler\/icons-react)["']/.test(textOf(path)))).toEqual([]);
});

test('core knows nothing of the screens, of React or of the browser', () => {
  const wrong = core.filter((path) => /from '(react|[^']*\/features\/[^']*|[^']*\/connection\/browser\.ts)'|\b(window|document|localStorage)\./.test(textOf(path)));
  expect(wrong).toEqual([]);
});

test('the folders of core depend on each other one way', () => {
  const folderOf = (path: string) => (path.startsWith(`${shared}/`) ? path.slice(shared.length + 1) : path.startsWith('core/') ? path.slice(5) : undefined)?.split('/')[0];
  const uses = new Map<string, Set<string>>();
  for (const path of core.filter((one) => one.endsWith('.test.ts') === false)) {
    const folder = folderOf(path);
    for (const [, to] of textOf(path).matchAll(/from '((?:\.\.?\/)[^']+)'/g)) {
      const other = folderOf(join(path, '..', to!));
      if (other !== undefined && other !== folder) uses.set(folder!, (uses.get(folder!) ?? new Set()).add(other!));
    }
  }
  const reaches = (from: string, to: string, seen = new Set<string>()): boolean =>
    [...(uses.get(from) ?? [])].some((next) => next === to || (seen.has(next) === false && reaches(next, to, seen.add(next))));
  uses.delete('connection'); // it and `copy` use each other, as when it was outside of core
  expect([...uses.keys()].filter((folder) => reaches(folder, folder))).toEqual([]);
});

test('no component calls a hook after it could have returned', () => {
  // React stops the whole page when the number of hooks changes from one drawing to the next
  const late = files.filter((path) => path.endsWith('.tsx') || path.includes('/use')).flatMap((path) => {
    let hasReturned = false;
    return textOf(path).split('\n').flatMap((line) => {
      if (/^\S/.test(line)) hasReturned = false;
      const isLate = hasReturned && /^  (?! ).*\buse[A-Z]\w*\(/.test(line);
      if (/^  (if \(.*\breturn\b|return\b)/.test(line)) hasReturned = true;
      return isLate ? [`${path}: ${line.trim().slice(0, 80)}`] : [];
    });
  });
  expect(late).toEqual([]);
});

test('what is shared takes nothing from the page', () => {
  expect(core.filter((path) => path.startsWith(shared) && /from '[^']*web\/src\//.test(textOf(path)))).toEqual([]);
});
