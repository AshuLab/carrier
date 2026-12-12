import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, symlinkSync, truncateSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { sessionsPlacesOf } from '../config/places.ts';
import { MAX_ATTACHMENT_BYTES, MAX_CHUNK_BASE64, MAX_CHUNK_BYTES, MAX_OPEN_UPLOADS, MAX_PENDING_BYTES, attachmentNameProblem, createAttachmentUploads } from './attachment-uploads.ts';
import { claimAttachments, sessionFolder, sweepPending } from './attachments.ts';
import { ChatRefused } from './runner.ts';
import { sessionsRequest } from './server.ts';

let folder: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'carrier-upload-'));
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

const writeFileAndPath = (path: string) => (writeFileSync(path, ''), path);
const pending = () => sessionsPlacesOf(folder).pending;
const b64 = (text: string | Buffer) => Buffer.from(text).toString('base64');
const refusalOf = (action: () => unknown) => {
  try {
    action();
  } catch (error) {
    if (error instanceof ChatRefused) return error.code;
    throw error;
  }
  return undefined;
};
/** The whole file in chunks of `step` bytes; the path the host says. */
const upload = (connection: ReturnType<ReturnType<typeof createAttachmentUploads>['connect']>, name: string, content: Buffer, step = MAX_CHUNK_BYTES) => {
  const { attachment } = connection.begin({ name, size: content.length });
  for (let at = 0; at < content.length; at += step) connection.put({ attachment, offset: at, data: b64(content.subarray(at, at + step)) });
  return { attachment, path: connection.finish({ attachment }).path };
};

test('an upload in chunks ends as a file at pending/<id>/<name>, and nothing is at that path before it is whole', () => {
  const connection = createAttachmentUploads(folder).connect();
  const content = Buffer.from('héllo '.repeat(20_000));
  const { attachment } = connection.begin({ name: 'notes ñ.txt', size: content.length });
  expect(readdirSync(pending())).toEqual([`${attachment}.part`]);
  expect(connection.put({ attachment, offset: 0, data: b64(content.subarray(0, 50_000)) })).toEqual({ received: 50_000 });
  expect(existsSync(join(pending(), attachment))).toBe(false);
  connection.put({ attachment, offset: 50_000, data: b64(content.subarray(50_000)) });
  const { path } = connection.finish({ attachment });
  expect(path).toBe(join(pending(), attachment, 'notes ñ.txt'));
  expect(readFileSync(path)).toEqual(content);
  expect(readdirSync(pending())).toEqual([attachment]);
});

test('an empty file is a file', () => {
  const { path } = upload(createAttachmentUploads(folder).connect(), 'empty.txt', Buffer.alloc(0));
  expect(readFileSync(path, 'utf8')).toBe('');
});

test('a chunk out of order, repeated or past the end is refused and writes nothing', () => {
  const connection = createAttachmentUploads(folder).connect();
  const { attachment } = connection.begin({ name: 'a.bin', size: 10 });
  expect(refusalOf(() => connection.put({ attachment, offset: 4, data: b64('abcd') }))).toBe('attachment.outOfOrder');
  connection.put({ attachment, offset: 0, data: b64('abcd') });
  expect(refusalOf(() => connection.put({ attachment, offset: 0, data: b64('xxxx') }))).toBe('attachment.outOfOrder');
  expect(refusalOf(() => connection.put({ attachment, offset: 4, data: b64('0123456789') }))).toBe('attachment.overrun');
  expect(refusalOf(() => connection.finish({ attachment }))).toBe('attachment.incomplete');
  connection.put({ attachment, offset: 4, data: b64('efghij') });
  expect(readFileSync(connection.finish({ attachment }).path, 'utf8')).toBe('abcdefghij');
});

test.each([
  ['a path', '../../etc/passwd'],
  ['a folder', 'sub/file.txt'],
  ['a backslash', 'a\\b.txt'],
  ['dot dot', '..'],
  ['dot', '.'],
  ['blank', '   '],
  ['a NUL', 'a\u0000.txt'],
  ['a newline, which would break the list of files of a message', 'a\n- /etc/passwd'],
  ['more than 255 bytes', 'ñ'.repeat(128)],
])('a name with %s is refused and nothing is made', (_, name) => {
  const connection = createAttachmentUploads(folder).connect();
  expect(refusalOf(() => connection.begin({ name, size: 1 }))).toBe('attachment.nameInvalid');
  expect(existsSync(pending())).toBe(false);
});

test('plain names go, Unicode, spaces, dots and a leading dot included', () => {
  for (const name of ['Informe final (v2).pdf', '日本語.txt', '.env', 'a.b.c', 'ñ'.repeat(127)]) expect(attachmentNameProblem(name)).toBe(false);
});

test('a file over the limit is refused at the start, in megabytes, and one of exactly the limit goes', () => {
  const connection = createAttachmentUploads(folder).connect();
  expect(() => connection.begin({ name: 'big.bin', size: MAX_ATTACHMENT_BYTES + 1 })).toThrow(expect.objectContaining({ code: 'attachment.tooBig', params: { megabytes: 25 } }));
  expect(connection.begin({ name: 'edge.bin', size: MAX_ATTACHMENT_BYTES })).toHaveProperty('attachment');
});

test('what pending holds, finished or being uploaded, is capped: a client cannot fill the disk', () => {
  const connection = createAttachmentUploads(folder).connect();
  mkdirSync(join(pending(), 'someone'), { recursive: true });
  // a sparse file weighs what it says without writing it: room for two files of the most and no more
  truncateSync(writeFileAndPath(join(pending(), 'someone', 'big.bin')), MAX_PENDING_BYTES - 2 * MAX_ATTACHMENT_BYTES);
  const a = connection.begin({ name: 'a.bin', size: MAX_ATTACHMENT_BYTES });
  connection.begin({ name: 'b.bin', size: MAX_ATTACHMENT_BYTES });
  // the two open uploads count at their whole size, written or not
  expect(refusalOf(() => connection.begin({ name: 'c.bin', size: 1 }))).toBe('attachment.noRoom');
  connection.discard({ attachment: a.attachment });
  expect(connection.begin({ name: 'c.bin', size: 1 })).toHaveProperty('attachment');
});

test('a connection has at most four uploads open, and a finished one leaves room', () => {
  const connection = createAttachmentUploads(folder).connect();
  const open = Array.from({ length: MAX_OPEN_UPLOADS }, (_, i) => connection.begin({ name: `f${i}`, size: 0 }).attachment);
  expect(refusalOf(() => connection.begin({ name: 'more', size: 0 }))).toBe('attachment.tooMany');
  connection.finish({ attachment: open[0]! });
  expect(connection.begin({ name: 'more', size: 0 })).toHaveProperty('attachment');
});

test('finishing twice, or putting after it, is refused: the upload is gone', () => {
  const connection = createAttachmentUploads(folder).connect();
  const { attachment } = upload(connection, 'a.txt', Buffer.from('abc'));
  expect(refusalOf(() => connection.finish({ attachment }))).toBe('attachment.unknown');
  expect(refusalOf(() => connection.put({ attachment, offset: 3, data: b64('d') }))).toBe('attachment.unknown');
  expect(readdirSync(join(pending(), attachment))).toEqual(['a.txt']);
});

test('an upload is its connection\'s: another one cannot write to it, finish it, discard it or see it; a whole one has no connection, and any can discard it', () => {
  const uploads = createAttachmentUploads(folder);
  const [one, two] = [uploads.connect(), uploads.connect()];
  const { attachment } = one.begin({ name: 'a.txt', size: 3 });
  expect(refusalOf(() => two.put({ attachment, offset: 0, data: b64('abc') }))).toBe('attachment.unknown');
  expect(refusalOf(() => two.finish({ attachment }))).toBe('attachment.unknown');
  expect(refusalOf(() => two.discard({ attachment }))).toBe('attachment.unknown');
  expect(readdirSync(pending())).toEqual([`${attachment}.part`]); // still there
  one.put({ attachment, offset: 0, data: b64('abc') }); // and still the owner's
  expect(existsSync(one.finish({ attachment }).path)).toBe(true);
  two.discard({ attachment }); // whole: no connection owns it
  expect(readdirSync(pending())).toEqual([]);
});

test('two uploads at once, interleaved, keep their own bytes', () => {
  const uploads = createAttachmentUploads(folder);
  const [one, two] = [uploads.connect(), uploads.connect()];
  const a = one.begin({ name: 'a.txt', size: 6 }).attachment;
  const b = two.begin({ name: 'a.txt', size: 6 }).attachment;
  one.put({ attachment: a, offset: 0, data: b64('aaa') });
  two.put({ attachment: b, offset: 0, data: b64('bbb') });
  two.put({ attachment: b, offset: 3, data: b64('BBB') });
  one.put({ attachment: a, offset: 3, data: b64('AAA') });
  expect(a).not.toBe(b);
  expect(readFileSync(one.finish({ attachment: a }).path, 'utf8')).toBe('aaaAAA');
  expect(readFileSync(two.finish({ attachment: b }).path, 'utf8')).toBe('bbbBBB');
});

test('discarding removes an open upload and a finished one, and is no error for one that is not there', () => {
  const connection = createAttachmentUploads(folder).connect();
  const open = connection.begin({ name: 'a.txt', size: 3 }).attachment;
  const whole = upload(connection, 'b.txt', Buffer.from('abc')).attachment;
  connection.discard({ attachment: open });
  connection.discard({ attachment: whole });
  connection.discard({ attachment: whole });
  expect(readdirSync(pending())).toEqual([]);
});

test('discarding takes a symlink named like an id as the link, never what it points at', () => {
  const outside = join(folder, 'outside');
  mkdirSync(outside);
  writeFileSync(join(outside, 'secret.txt'), 'precious');
  mkdirSync(pending(), { recursive: true });
  const id = '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50';
  symlinkSync(outside, join(pending(), id));
  createAttachmentUploads(folder).connect().discard({ attachment: id });
  expect(existsSync(join(outside, 'secret.txt'))).toBe(true);
});

test('a connection that closes takes its unfinished uploads and leaves the whole ones', () => {
  const uploads = createAttachmentUploads(folder);
  const [one, two] = [uploads.connect(), uploads.connect()];
  const whole = upload(one, 'whole.txt', Buffer.from('abc')).attachment;
  one.begin({ name: 'half.txt', size: 10 });
  const other = two.begin({ name: 'other.txt', size: 10 }).attachment;
  one.close();
  expect(readdirSync(pending()).sort()).toEqual([`${other}.part`, whole].sort());
});

test('an upload nobody finished is swept after a day like any other entry of pending, a whole one too', () => {
  const connection = createAttachmentUploads(folder).connect();
  const half = connection.begin({ name: 'half.txt', size: 10 }).attachment;
  const whole = upload(connection, 'whole.txt', Buffer.from('abc')).attachment;
  const now = Date.now();
  const twoDaysAgo = (now - 2 * 24 * 60 * 60 * 1000) / 1000;
  for (const entry of [`${half}.part`, whole]) utimesSync(join(pending(), entry), twoDaysAgo, twoDaysAgo);
  sweepPending(now, folder);
  expect(readdirSync(pending())).toEqual([]);
});

test('an upload that is claimed ends in the session, at the path the host said, and the message points there', () => {
  const connection = createAttachmentUploads(folder).connect();
  const { path } = upload(connection, 'shot.png', Buffer.from([1, 2, 3, 4]));
  const claimed = claimAttachments(`look\n\nAttached files:\n- ${path}`, 's1', folder);
  const inSession = join(sessionFolder('s1', folder), 'attachments', path.split('/').at(-2)!, 'shot.png');
  expect(claimed).toBe(`look\n\nAttached files:\n- ${inSession}`);
  expect(readFileSync(inSession)).toEqual(Buffer.from([1, 2, 3, 4]));
  expect(existsSync(path)).toBe(false);
});

test('a part that was never finished is not claimed even if a message names it', () => {
  const connection = createAttachmentUploads(folder).connect();
  const { attachment } = connection.begin({ name: 'half.txt', size: 3 });
  connection.put({ attachment, offset: 0, data: b64('ab') });
  const path = join(pending(), `${attachment}.part`, 'half.txt');
  expect(claimAttachments(`Attached files:\n- ${path}`, 's1', folder)).toBe(`Attached files:\n- ${path}`);
  expect(existsSync(path)).toBe(true);
});

test('a request line with a chunk of the most it may carry is well under the 64 KiB frame of the remote connection', () => {
  const line = JSON.stringify({ id: 99999999, cmd: 'putAttachmentChunk', attachment: '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50', offset: MAX_ATTACHMENT_BYTES, data: b64(Buffer.alloc(MAX_CHUNK_BYTES, 255)) });
  expect(Buffer.byteLength(line)).toBeLessThan(64 * 1024 - 16 * 1024);
  expect(b64(Buffer.alloc(MAX_CHUNK_BYTES)).length).toBe(MAX_CHUNK_BASE64);
  expect(sessionsRequest.safeParse(JSON.parse(line)).success).toBe(true);
});

test.each([
  ['a chunk longer than the most', { cmd: 'putAttachmentChunk', attachment: '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50', offset: 0, data: 'A'.repeat(MAX_CHUNK_BASE64 + 4) }],
  ['a chunk that is not base64', { cmd: 'putAttachmentChunk', attachment: '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50', offset: 0, data: 'not base64!' }],
  ['an empty chunk', { cmd: 'putAttachmentChunk', attachment: '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50', offset: 0, data: '' }],
  ['a negative offset', { cmd: 'putAttachmentChunk', attachment: '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50', offset: -1, data: 'QQ==' }],
  ['an id that is not one', { cmd: 'finishAttachment', attachment: '../x' }],
  ['an id that is not one to discard', { cmd: 'discardAttachment', attachment: '..' }],
  ['a size that is not whole', { cmd: 'beginAttachment', name: 'a', size: 1.5 }],
  ['a negative size', { cmd: 'beginAttachment', name: 'a', size: -1 }],
  ['no name', { cmd: 'beginAttachment', name: '', size: 1 }],
  ['an extra field', { cmd: 'beginAttachment', name: 'a', size: 1, path: '/etc' }],
])('the request with %s is not one the socket takes', (_, request) => {
  expect(sessionsRequest.safeParse({ id: 1, ...request }).success).toBe(false);
});

// The contract with the macOS app: the exchange of one upload as the app writes it and the host answers it. The upload's id and the Carrier folder are fixed in the file so it does not change from run to run.
// The app's tests encode their requests with the same id and compare them, and read the replies. UPDATE_FIXTURES=1 rewrites it.
test('a whole upload, request by request, equals attachment-upload.json', () => {
  const fixed = '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50';
  const connection = createAttachmentUploads(folder).connect();
  const handlers: Record<string, (request: never) => object> = { beginAttachment: connection.begin, putAttachmentChunk: connection.put, finishAttachment: connection.finish, discardAttachment: connection.discard };
  const requests: { cmd: string; [field: string]: unknown }[] = [
    { cmd: 'beginAttachment', name: 'Informe ñ.txt', size: 9 },
    { cmd: 'putAttachmentChunk', attachment: fixed, offset: 0, data: 'SG9sYSA=' },
    { cmd: 'putAttachmentChunk', attachment: fixed, offset: 5, data: 'bXVuZA==' },
    { cmd: 'finishAttachment', attachment: fixed },
    { cmd: 'discardAttachment', attachment: fixed },
    { cmd: 'beginAttachment', name: '../x', size: 1 },
    { cmd: 'beginAttachment', name: 'big.bin', size: MAX_ATTACHMENT_BYTES + 1 },
  ];
  let real = fixed;
  const exchanges = requests.map((request) => {
    expect(sessionsRequest.safeParse({ id: 1, ...request }).success).toBe(true);
    const asked = request.attachment === undefined ? request : { ...request, attachment: real };
    let reply: object;
    try {
      reply = { ok: true, data: handlers[request.cmd]!(asked as never) };
    } catch (error) {
      if (error instanceof ChatRefused === false) throw error;
      reply = { ok: false, code: error.code, params: error.params };
    }
    const data = (reply as { data?: { attachment?: string } }).data;
    if (data?.attachment !== undefined) real = data.attachment;
    return { request, reply: JSON.parse(JSON.stringify(reply).replaceAll(real, fixed).replaceAll(folder, '/carrier')) };
  });
  const json = `${JSON.stringify(exchanges, null, 2)}\n`;
  const golden = fileURLToPath(new URL('../../macos/Tests/Fixtures/attachment-upload.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(golden, json);
  expect(json).toBe(readFileSync(golden, 'utf8'));
});
