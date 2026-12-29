import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { settled } from '../../../../src/client/base/fake.ts';
import { keepExplorer, keptExplorer } from './kept.ts';
import { clicked, fitted, lineReference, linesText, matchesIn, moved } from './lines.ts';
import { fileLinks, linkAction, type FileLink } from './links.ts';
import { fileMentions } from './mentions.ts';
import { fileSearch } from './search.ts';
import { changedRows, treeRows, treeStep, type Changes, type Entry, type Folder, type TreeRow } from './tree.ts';
import { noVisits, step, visit } from './visits.ts';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

const entry = (name: string, kind: Entry['kind'] = 'file'): Entry => ({ name, kind, size: 0, modifiedAt: 0, executable: false, ignored: false });
const folder = (entries: Entry[], truncated = false): Folder => ({ entries, truncated, hidden: 0 });
const folders = { '': folder([entry('src', 'folder'), { ...entry('way', 'link'), folder: true }, entry('a.ts')]), src: folder([entry('deep', 'folder'), entry('b.ts')], true) };
const paths = (rows: TreeRow[]) => rows.map((row) => (row.row === 'entry' ? row.path : `${row.row} ${row.path}`));

test('the tree: open folders under their row, one being read, and the marks of what changed', () => {
  const rows = treeRows(folders, new Set(['src', 'src/deep']), [{ path: 'src/b.ts', status: 'M' } as Changes['files'][number]]);
  expect(paths(rows)).toEqual(['src', 'src/deep', 'loading src/deep', 'src/b.ts', 'cut src', 'way', 'a.ts']);
  expect(rows[0]).toMatchObject({ holdsChanges: true, open: true });
  expect(rows[3]).toMatchObject({ change: 'M', depth: 1 });
  expect(rows[5]).toMatchObject({ kind: 'folder' });
  const changes = { files: [{ path: 'z/a.ts', status: 'A' }, { path: 'B.ts', status: 'D' }], truncated: false } as Changes;
  expect(changedRows(changes)).toMatchObject([{ name: 'a.ts', within: 'z' }, { name: 'B.ts', change: 'D' }]);
});

test('the keys of the tree', () => {
  const rows = treeRows(folders, new Set(['src']));
  const go = (key: Parameters<typeof treeStep>[0], from?: string) => treeStep(key, rows, from);
  expect([go('down'), go('end'), go('up', 'src'), go('down', 'src')]).toEqual([{ select: 'src' }, { select: 'a.ts' }, undefined, { select: 'src/deep' }]);
  expect([go('right', 'src'), go('left', 'src'), go('right', 'way'), go('left', 'src/b.ts'), go('left', 'a.ts')]).toEqual([{ select: 'src/deep' }, { toggle: 'src' }, { toggle: 'way' }, { select: 'src' }, undefined]);
  expect([go('activate', 'way'), go('activate', 'a.ts'), go('right', 'a.ts')]).toEqual([{ toggle: 'way' }, { show: 'a.ts' }, undefined]);
});

test('back and forward between files, and how each session was left', () => {
  const place = (path: string) => ({ path, folder: false });
  const two = visit(visit(visit(noVisits, place('a')), place('a')), place('b'));
  expect(two).toMatchObject({ places: [{ path: 'a' }, { path: 'b' }], at: 1 });
  expect(step(step(two, -1), -1).at).toBe(0);
  expect(visit(step(two, -1), place('c')).places.map(({ path }) => path)).toEqual(['a', 'c']);

  const kept = new Map<string, string>();
  const memory = { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value), removeItem: () => {} };
  for (let id = 0; id < 60; id++) keepExplorer(memory, `s${id}`, { isOpen: true, expanded: ['src'], shown: { path: 'a', folder: false, line: 3 }, tab: 'changes' });
  expect(keptExplorer(memory, 's59')).toEqual({ isOpen: true, expanded: ['src'], shown: { path: 'a', folder: false, line: 3 }, tab: 'changes' });
  expect(keptExplorer(memory, 's9')).toEqual({ isOpen: false, expanded: [] });
  expect(keptExplorer(memory, 's10').isOpen).toBe(true);
  expect(keptExplorer({ getItem: () => '{"s":{"expanded":[1],"shown":{},"tab":"x"}}' }, 's')).toEqual({ isOpen: false, expanded: [] });
});

test('the lines picked in a file, and the words found in it', () => {
  const one = clicked(3, false, undefined);
  expect(clicked(3, false, one)).toBeUndefined();
  const some = clicked(1, true, one);
  expect([lineReference('a.ts'), lineReference('a.ts', one), lineReference('a.ts', some)]).toEqual(['a.ts', 'a.ts:3', 'a.ts:1-3']);
  expect(linesText('x\ny\nz\nw', some!)).toBe('x\ny\nz');
  expect([moved(1, false, undefined, 4), moved(1, true, one, 4), moved(1, false, { anchor: 4, head: 4 }, 4)]).toEqual([{ anchor: 1, head: 1 }, { anchor: 3, head: 4 }, { anchor: 4, head: 4 }]);
  expect([fitted(some, 2), fitted(one, 2)]).toEqual([{ anchor: 2, head: 1 }, undefined]);
  expect(matchesIn('A.b a.B\naxb', 'a.b')).toEqual([{ line: 1, start: 0, length: 3 }, { line: 1, start: 4, length: 3 }]);
});

test('a search says what answers the last words, and a name is asked once until a turn ends', async () => {
  const asked: string[] = [];
  const answers = new Map<string, (paths: string[]) => void>();
  const search = fileSearch({ search: (words) => new Promise((resolve) => (asked.push(words), answers.set(words, (found) => resolve({ matches: found.map((path) => ({ path })), truncated: false } as never)))) });
  search.type('a');
  search.type('ab');
  await vi.advanceTimersByTimeAsync(150);
  search.type('abc ');
  await vi.advanceTimersByTimeAsync(150);
  answers.get('abc')!(['abc.ts']);
  answers.get('ab')!(['ab.ts']);
  await settled();
  expect([asked, search.state().paths, search.state().searching]).toEqual([['ab', 'abc'], ['abc.ts'], false]);

  const names: string[][] = [];
  const links = fileLinks({ links: async (batch) => (names.push(batch), { links: batch.filter((name) => name === 'a.ts').map((name) => ({ name }) as FileLink) }) as never });
  links.ask(['a.ts', 'b.ts']);
  links.ask(['b.ts', 'c.ts']);
  await settled();
  links.turnEnded();
  await settled();
  expect(names).toEqual([['a.ts', 'b.ts', 'c.ts'], ['b.ts', 'c.ts']]);
  expect(Object.keys(links.state().found)).toEqual(['a.ts']);
});

test('the names of files in what an agent wrote, with their line; code, addresses and versions are none', () => {
  expect(fileMentions('I changed `src/a.ts:42` and src/b.test.ts:3-8. See README.md, `docs/` and `Makefile`.')).toEqual(['src/a.ts:42', 'docs/', 'Makefile', 'src/b.test.ts:3-8', 'README.md']);
  expect(fileMentions('`pnpm test a.ts` res.json() process.env Node.js 1.5 and/or/ https://x.dev/a.ts\n```ts\nimport "./c.ts"\n```')).toEqual([]);
});

test('a file is opened or shown on this machine only, and one outside the folder of the session is only shown', () => {
  const inside = { name: 'a.ts', path: 'src/a.ts', kind: 'file', inside: true, line: 3 } as FileLink;
  const outside = { name: '/etc/hosts', path: '/etc/hosts', kind: 'file', inside: false } as FileLink;
  expect(linkAction(inside, '/work')).toEqual({ do: 'reveal', path: 'src/a.ts', line: 3, isFolder: false });
  expect(linkAction(inside, '/work', { mod: true })).toEqual({ do: 'open', path: '/work/src/a.ts' });
  expect(linkAction(inside, '/work', { mod: true, alt: true })).toEqual({ do: 'show', path: '/work/src/a.ts' });
  expect(linkAction(inside, undefined, { mod: true })).toMatchObject({ do: 'reveal' });
  expect([linkAction(outside, '/work'), linkAction(outside, '/work', { mod: true }), linkAction(outside, undefined, { mod: true })]).toEqual([{ do: 'show', path: '/etc/hosts' }, { do: 'open', path: '/etc/hosts' }, undefined]);
});
