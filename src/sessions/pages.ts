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

/** A script or a stylesheet of a file or an address: the apps show a page with no network and no files, so it would come out broken. */
const outside = /<script\b[^>]*?\ssrc\s*=\s*["']?(?!data:|blob:)([^"'\s>]+)|<link\b(?=[^>]*\brel\s*=\s*["']?stylesheet)[^>]*?\shref\s*=\s*["']?(?!data:)([^"'\s>]+)/i;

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
  const found = outside.exec(html);
  if (found !== null) {
    const address = (found[1] ?? found[2]!).slice(0, 200);
    throw new ChatRefused('page.outside', `The page has no network and no files beside it, so ${address} would not load: put its content inside the page`, { address });
  }
  const page = randomUUID();
  await mkdir(join(sessionFolder(sessionId), 'pages'), { recursive: true });
  await writeFile(pagePath(sessionId, page), html, { mode: 0o600 });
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
