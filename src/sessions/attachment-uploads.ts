import { randomUUID } from 'node:crypto';
import { appendFileSync, mkdirSync, lstatSync, readdirSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { sessionsPlacesOf } from '../config/places.ts';
import { ChatRefused } from './runner.ts';

// A client that is not on the host's machine cannot copy a file into `sessions/pending`: it sends it over the connection, in chunks small enough for a frame of the
// remote connection (kept far under its 1 MiB), and the host writes it there itself, in the layout `claimAttachments` understands (`pending/<id>/<name>`), and says the path when it is whole.
// While it is not whole it lives in `pending/<id>.part/`, which is no id `claimAttachments` takes and which the day sweep of pending removes like any other entry.
// A connection that closes takes its unfinished uploads with it; a whole one stays until the message that names it is sent, `discardAttachment` or the day sweep.

const log = createScopedLogger('sessions');

/** The most a file may weigh: the app's own limit (`attachmentSizeLimit`), which a host does not raise. */
export const MAX_ATTACHMENT_BYTES = 25 * 1024 * 1024;
/** The most a chunk may carry: its base64 (`MAX_CHUNK_BASE64`) with the rest of the request is far under the 1 MiB a remote frame holds. */
export const MAX_CHUNK_BYTES = 32 * 1024;
export const MAX_CHUNK_BASE64 = Math.ceil(MAX_CHUNK_BYTES / 3) * 4;
/** The most `sessions/pending` holds, what is being uploaded counted at its whole size: a client cannot fill the host's disk. */
export const MAX_PENDING_BYTES = 1024 * 1024 * 1024;
/** The uploads one connection may have open at the same time. */
export const MAX_OPEN_UPLOADS = 4;
const MAX_NAME_BYTES = 255;
const MIB = 1024 * 1024;

export const attachmentNameProblem = (name: string): boolean =>
  name.trim() === '' || name === '.' || name === '..' || Buffer.byteLength(name) > MAX_NAME_BYTES || /[/\\\u0000-\u001f\u007f]/.test(name);

type Upload = { owner: object; name: string; size: number; written: number; dir: string };

/** What a connection does about uploads; `close` ends its unfinished ones. */
export type AttachmentConnection = {
  begin(args: { name: string; size: number }): { attachment: string };
  put(args: { attachment: string; offset: number; data: string }): { received: number };
  finish(args: { attachment: string }): { path: string };
  discard(args: { attachment: string }): Record<string, never>;
  close(): void;
};

const bytesIn = (dir: string): number => {
  let total = 0;
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const path = join(dir, entry.name);
    // a symlink is never followed: it weighs what the link weighs
    total += entry.isDirectory() ? bytesIn(path) : lstatSync(path, { throwIfNoEntry: false })?.size ?? 0;
  }
  return total;
};

export function createAttachmentUploads(folder?: string) {
  const pending = () => sessionsPlacesOf(folder).pending;
  const open = new Map<string, Upload>();

  /** What pending holds as of now, and what the open uploads have still to write. */
  const used = () => {
    let total = 0;
    try {
      total = bytesIn(pending());
    } catch {
      // nothing was ever dropped
    }
    for (const upload of open.values()) total += upload.size - upload.written;
    return total;
  };

  const forget = (id: string) => {
    const upload = open.get(id);
    if (upload === undefined) return;
    open.delete(id);
    rmSync(upload.dir, { recursive: true, force: true });
  };

  return {
    connect(): AttachmentConnection {
      const owner = {};
      const own = (id: string) => {
        const upload = open.get(id);
        if (upload === undefined || upload.owner !== owner) throw new ChatRefused('attachment.unknown', 'There is no upload open with that id', {});
        return upload;
      };
      return {
        begin({ name, size }) {
          if (attachmentNameProblem(name)) throw new ChatRefused('attachment.nameInvalid', 'The file name is not a plain name', {});
          if (size > MAX_ATTACHMENT_BYTES) throw new ChatRefused('attachment.tooBig', `The file is ${size} bytes; a file may hold at most ${MAX_ATTACHMENT_BYTES / MIB} MiB`, { megabytes: MAX_ATTACHMENT_BYTES / MIB });
          if ([...open.values()].filter((upload) => upload.owner === owner).length >= MAX_OPEN_UPLOADS) throw new ChatRefused('attachment.tooMany', 'Too many files are being uploaded at once', { count: MAX_OPEN_UPLOADS });
          if (used() + size > MAX_PENDING_BYTES) throw new ChatRefused('attachment.noRoom', 'The host holds too many files waiting for a message; they are removed after a day', {});
          const id = randomUUID();
          const dir = join(pending(), `${id}.part`);
          try {
            mkdirSync(dir, { recursive: true });
            writeFileSync(join(dir, name), '', { flag: 'wx' });
          } catch (error) {
            rmSync(dir, { recursive: true, force: true });
            log.error('an upload could not be started', error);
            throw new ChatRefused('attachment.writeFailed', 'The host could not write the file', {});
          }
          open.set(id, { owner, name, size, written: 0, dir });
          return { attachment: id };
        },
        put({ attachment, offset, data }) {
          const upload = own(attachment);
          if (offset !== upload.written) throw new ChatRefused('attachment.outOfOrder', `The chunk starts at ${offset} and the host expects ${upload.written}`, { expected: upload.written });
          const chunk = Buffer.from(data, 'base64');
          if (upload.written + chunk.length > upload.size) throw new ChatRefused('attachment.overrun', 'The file is longer than it said it was', {});
          try {
            appendFileSync(join(upload.dir, upload.name), chunk);
          } catch (error) {
            forget(attachment);
            log.error('an upload chunk could not be written', error);
            throw new ChatRefused('attachment.writeFailed', 'The host could not write the file', {});
          }
          upload.written += chunk.length;
          return { received: upload.written };
        },
        finish({ attachment }) {
          const upload = own(attachment);
          if (upload.written !== upload.size) throw new ChatRefused('attachment.incomplete', `${upload.written} of ${upload.size} bytes arrived`, { received: upload.written, size: upload.size });
          const whole = join(pending(), attachment);
          try {
            renameSync(upload.dir, whole);
          } catch (error) {
            forget(attachment);
            log.error('an upload could not be finished', error);
            throw new ChatRefused('attachment.writeFailed', 'The host could not write the file', {});
          }
          open.delete(attachment);
          return { path: join(whole, upload.name) };
        },
        // an upload that is open goes at once, and only for the connection that began it; a whole one goes from pending, and one that is not there is already as the client wants it
        discard({ attachment }) {
          if (open.has(attachment)) {
            own(attachment);
            forget(attachment);
          } else rmSync(join(pending(), attachment), { recursive: true, force: true });
          return {};
        },
        close() {
          for (const [id, upload] of open) if (upload.owner === owner) forget(id);
        },
      };
    },
  };
}

export type AttachmentUploads = ReturnType<typeof createAttachmentUploads>;
