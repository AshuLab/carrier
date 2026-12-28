import { randomUUID } from 'node:crypto';
import { constants } from 'node:fs';
import { mkdir, open, readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { sessionFolder } from './attachments.ts';
import { ChatRefused } from './runner.ts';

// The HTML pages an agent shows in its conversation (docs/specs/html-pages.md): a copy of each is kept in the session's own folder, `data/<session>/pages/<id>.html`, and goes with it.

const MIB = 1024 * 1024;
/** As an image of the explorer: in base64 it stays under the 8 MiB of a reply. */
export const MAX_PAGE_BYTES = 5 * MIB;

const pagePath = (sessionId: string, page: string) => join(sessionFolder(sessionId), 'pages', `${page}.html`);

const address = /^(?!data:|blob:)[^\s]/i;
/** An import of a whole statement, so one a comment or a string names is not taken for it. The lengths are bounded, or a long page would be read again from each word. */
const imports = [/(?:^|[;\n])\s{0,40}import\b[^;"'`(=]{0,2000}["'](https?:\/\/[^"'\s]+)/, /(?:^|[;\n=({,>]|\bawait|\breturn)\s{0,40}import\(\s{0,40}["'`](https?:\/\/[^"'`\s]+)/];
const mapped = /:\s{0,40}"(https?:\/\/[^"\s]+)/;

/** The attributes of a tag, by name in lower case. */
function attributesOf(text: string) {
  const found = new Map<string, string>();
  for (const [, name, double, single, bare] of text.matchAll(/([^\s"'<>/=]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/g)) found.set(name!.toLowerCase(), (double ?? single ?? bare ?? '').trim());
  return found;
}

/** What a script would load: its file, or an address it imports or maps. */
function loadedBy(script: Map<string, string>, text: string): string | undefined {
  const type = script.get('type')?.toLowerCase() ?? '';
  const src = script.get('src');
  if (src !== undefined) return address.test(src) ? src : undefined;
  if (type === 'importmap') return mapped.exec(text)?.[1];
  if (type !== '' && type !== 'module' && type.includes('javascript') === false) return undefined;
  return imports.map((form) => form.exec(text)?.[1]).find((found) => found !== undefined);
}

/**
 * The first script or stylesheet of a file or an address: the apps show a page with no network and no files, so it would come out broken.
 * A help for the agent and not the isolation, so in doubt a page passes. One pass, as a page can be 5 MiB: what is inside a comment, a script or any element of plain text is not a tag.
 */
function outside(html: string): string | undefined {
  const tags = /<!--|<(script|link|style|textarea|template|title)\b([^"'<>]*(?:(?:"[^"]*"|'[^']*')[^"'<>]*){0,40})>/gi;
  for (let tag = tags.exec(html); tag !== null; tag = tags.exec(html)) {
    const name = tag[1]?.toLowerCase();
    if (name === 'link') {
      const link = attributesOf(tag[2]!);
      const href = link.get('href') ?? '';
      if (link.get('rel')?.toLowerCase().split(/\s+/).includes('stylesheet') && address.test(href)) return href;
      continue;
    }
    const end = name === undefined ? /-->/g : new RegExp(`</${name}`, 'gi');
    end.lastIndex = tags.lastIndex;
    const close = end.exec(html)?.index ?? html.length;
    const loaded = name === 'script' ? loadedBy(attributesOf(tag[2]!), html.slice(tags.lastIndex, close)) : undefined;
    if (loaded !== undefined) return loaded;
    tags.lastIndex = close;
  }
  return undefined;
}

const tooBig = () => new ChatRefused('page.tooBig', `A page can have at most ${MAX_PAGE_BYTES / MIB} MB`, { megabytes: MAX_PAGE_BYTES / MIB });

async function readPage(path: string): Promise<string> {
  let handle;
  try {
    // non-blocking: a pipe would wait for a writer
    handle = await open(path, constants.O_RDONLY | constants.O_NONBLOCK);
    const found = await handle.stat();
    if (found.isFile() === false) throw new Error('not a file');
    if (found.size > MAX_PAGE_BYTES) throw tooBig();
    return await handle.readFile('utf8');
  } catch (error) {
    if (error instanceof ChatRefused) throw error;
    throw new ChatRefused('page.unreadable', 'That page cannot be read: pass the path of an .html file that exists');
  } finally {
    await handle?.close();
  }
}

/** Keeps a copy of the page (the HTML, or a file of the host, relative to `folder`) and answers its id. */
export async function keepPage(sessionId: string, folder: string, source: { html: string } | { path: string }): Promise<string> {
  const html = 'html' in source ? source.html : await readPage(resolve(folder, source.path));
  if (Buffer.byteLength(html) > MAX_PAGE_BYTES) throw tooBig();
  const loaded = outside(html)?.slice(0, 200);
  if (loaded !== undefined) {
    throw new ChatRefused('page.outside', `The page has no network and no files beside it, so ${loaded} would not load: put its content inside the page`, { address: loaded });
  }
  const page = randomUUID();
  await mkdir(join(sessionFolder(sessionId), 'pages'), { recursive: true });
  // the mark says UTF-8 to a browser that opens the file: Safari reads one that says nothing as windows-1252
  await writeFile(pagePath(sessionId, page), `\uFEFF${html.replace(/^\uFEFF/, '')}`, { mode: 0o600 });
  return page;
}

/** The bytes of a page in base64; `page` is an id the socket has checked to be one. */
export async function readKeptPage(sessionId: string, page: string): Promise<{ data: string }> {
  try {
    return { data: (await readFile(pagePath(sessionId, page))).toString('base64') };
  } catch {
    throw new ChatRefused('page.missing', 'This page is no longer there');
  }
}
