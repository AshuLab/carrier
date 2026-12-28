import { existsSync, mkdirSync, mkdtempSync, rmSync, truncateSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { htmlShow } from './mcp/html.ts';
import { keepPage, MAX_PAGE_BYTES, readKeptPage } from './pages.ts';

let dir: string;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'carrier-pages-'));
  vi.stubEnv('CARRIER_HOME', join(dir, 'home'));
});
afterEach(() => {
  vi.unstubAllEnvs();
  rmSync(dir, { recursive: true, force: true });
});

const textOf = async (page: string) => Buffer.from((await readKeptPage('s1', page)).data, 'base64').toString();
const marked = (html: string) => `\uFEFF${html}`;

test('a page is a copy in the session\'s folder: the file it came from can go', async () => {
  const file = join(dir, 'chart.html');
  writeFileSync(file, '<p>año</p>');
  const [absolute, relative] = [await keepPage('s1', '/nowhere', { path: file }), await keepPage('s1', dir, { path: 'chart.html' })];
  rmSync(file);
  expect(await textOf(absolute)).toBe(marked('<p>año</p>'));
  expect(await textOf(relative)).toBe(marked('<p>año</p>'));
  expect(existsSync(join(dir, 'home/sessions/data/s1/pages', `${absolute}.html`))).toBe(true);
  expect(await textOf(await keepPage('s1', dir, { html: '<b>hi</b>' }))).toBe(marked('<b>hi</b>'));
  expect(await textOf(await keepPage('s1', dir, { html: marked('<b>hi</b>') }))).toBe(marked('<b>hi</b>'));
});

test('what cannot be a page is refused in words: no file, a folder, one too big, and a page that is gone', async () => {
  mkdirSync(join(dir, 'folder.html'));
  writeFileSync(join(dir, 'big.html'), '');
  truncateSync(join(dir, 'big.html'), MAX_PAGE_BYTES + 1);
  for (const path of ['none.html', 'folder.html']) await expect(keepPage('s1', dir, { path })).rejects.toMatchObject({ code: 'page.unreadable' });
  await expect(keepPage('s1', dir, { path: 'big.html' })).rejects.toMatchObject({ code: 'page.tooBig', params: { megabytes: 5 } });
  await expect(readKeptPage('s1', '00000000-0000-4000-8000-000000000000')).rejects.toMatchObject({ code: 'page.missing' });
});

test('a script or a stylesheet the page would have to load is refused, naming it', async () => {
  for (const [html, address] of [
    ['<script src="https://cdn.example.com/chart.js"></script>', 'https://cdn.example.com/chart.js'],
    ['<script defer src=./app.js></script>', './app.js'],
    ['<LINK href=\'//x.test/a.css\' rel=\'stylesheet\'>', '//x.test/a.css'],
    ['<script/src="/app.js"></script>', '/app.js'],
    ['<!-- a --><link rel="preload stylesheet" href="a.css">', 'a.css'],
    ['<script>1</script><script type="module">import * as three from "https://x.test/three.js"</script>', 'https://x.test/three.js'],
    ['<script type="importmap">{"imports":{"three":"https://x.test/t.js"}}</script>', 'https://x.test/t.js'],
    ['<script type="module">const three = await import("https://x.test/t.js")</script>', 'https://x.test/t.js'],
    ['<script type="module">let a;import{b}from"https://x.test/b.js"</script>', 'https://x.test/b.js'],
    ['<script title="a > b" src="a.js"></script>', 'a.js'],
    ['<style>a::before{content:"<!--"}</style><script src="a.js"></script>', 'a.js'],
  ] as const) await expect(keepPage('s1', dir, { html })).rejects.toMatchObject({ code: 'page.outside', params: { address } });
  const fine = '<link rel="icon" href="https://x.test/i.png"><script src="data:text/javascript,1"></script><script>let src = "https://x.test"</script><a href="https://x.test">x</a>';
  const quoted = '<!-- <script src="https://x.test/a.js"></script> --><script>const s = \'<script src="https://x.test/a.js">\'</script><link rel="icon" data-href="stylesheet" href="i.png">';
  const samples = '<script type="module">// import x from "https://x.test/a.js"\nconst s = \'from "https://x.test"\'</script><textarea><script src="a.js"></script></textarea><template><link rel="stylesheet" href="a.css"></template><script data-note=" src=none">1</script><script type="application/json">{"a":"https://x.test"}</script>';
  for (const html of [fine, quoted, samples]) expect(await textOf(await keepPage('s1', dir, { html }))).toBe(marked(html));
});

test('a page of tags that never close is read in one pass', async () => {
  const started = performance.now();
  for (const piece of ['<script ', '<link ', '<!--', '<script>', '<link "', '<script \'"', '\n', 'import ', '<style>']) await keepPage('s1', dir, { html: `<script type="module">${piece.repeat(150_000)}</script>${piece.repeat(350_000)}` });
  expect(performance.now() - started).toBeLessThan(5000);
});

test('html_show takes a title and one of path and html', () => {
  const takes = (args: unknown) => htmlShow.input.safeParse(args).success;
  expect([takes({ title: 'A', path: '/tmp/a.html' }), takes({ title: 'A', html: '<p>' })]).toEqual([true, true]);
  expect(takes({ title: 'A', html: 'x'.repeat(170_001) })).toBe(false);
  expect([takes({ title: 'A' }), takes({ title: 'A', path: 'a.html', html: '<p>' }), takes({ title: 'A', path: '/etc/passwd' }), takes({ path: 'a.html' })]).toEqual([false, false, false, false]);
});
