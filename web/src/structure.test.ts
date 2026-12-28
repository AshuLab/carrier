import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';

const files = readdirSync(import.meta.dirname, { recursive: true, encoding: 'utf8' }).filter((path) => /(?<!\.generated)\.tsx?$/.test(path));
const textOf = (path: string) => readFileSync(join(import.meta.dirname, path), 'utf8');

test('no file has more than 400 lines, but the ones shadcn writes', () => {
  expect(files.filter((path) => path.startsWith('components/ui/') === false && textOf(path).split('\n').length > 401)).toEqual([]);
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
  const wrong = files.filter((path) => path.startsWith('core/') && /from '(react|[^']*\/features\/[^']*|[^']*\/connection\/browser\.ts)'|\b(window|document|localStorage)\./.test(textOf(path)));
  expect(wrong).toEqual([]);
});

test('the folders of core depend on each other one way', () => {
  const uses = new Map<string, Set<string>>();
  for (const path of files.filter((one) => one.startsWith('core/') && one.endsWith('.test.ts') === false)) {
    const [, folder] = path.split('/');
    for (const [, to] of textOf(path).matchAll(/from '((?:\.\.?\/)[^']+)'/g)) {
      const [top, other] = join(path, '..', to!).split('/');
      if (top === 'core' && other !== folder) uses.set(folder!, (uses.get(folder!) ?? new Set()).add(other!));
    }
  }
  const reaches = (from: string, to: string, seen = new Set<string>()): boolean =>
    [...(uses.get(from) ?? [])].some((next) => next === to || (seen.has(next) === false && reaches(next, to, seen.add(next))));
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
