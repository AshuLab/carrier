import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { sessionsPlacesOf } from '../config/places.ts';
import { ChatRefused } from './runner.ts';

const log = createScopedLogger('sessions');

// The images of the projects' icons (`icon.image` of `projects.json`): the sessions service owns the files, in `<folder>/sessions/project-icons/`, and picks every name itself.

/**
 * The most an image may hold once decoded. The remote connection caps one request frame at 64 KiB (`connection/remote/gateway.ts`) and the request carries the image as base64
 * (4 bytes for 3) beside a path of up to 4096 characters, so 32 KiB is what always fits; the sessions socket's own line limit (1 MiB) is looser.
 */
export const MAX_ICON_BYTES = 32 * 1024;
/** The base64 text of `MAX_ICON_BYTES`, padded: the longest `data` a request may carry. */
export const MAX_ICON_BASE64 = Math.ceil(MAX_ICON_BYTES / 3) * 4;

export type IconMime = 'image/png' | 'image/jpeg';

const formats: Record<IconMime, { extension: 'png' | 'jpg'; magic: number[] }> = {
  'image/png': { extension: 'png', magic: [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a] },
  'image/jpeg': { extension: 'jpg', magic: [0xff, 0xd8, 0xff] },
};

/** The names this service makes; any other name found in `projects.json` is not one of its files and is never read, written or deleted. */
const storedName = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(png|jpg)$/;

const startsWith = (bytes: Buffer, magic: number[]) => magic.every((byte, at) => bytes[at] === byte);

/** The bytes of a base64 text, or a `ChatRefused` saying why they are not an icon: not base64, empty, over the cap, or not the PNG or JPEG `mime` says by their first bytes. */
export function iconBytes(mime: IconMime, data: string): Buffer {
  if (data.length % 4 !== 0 || /^[A-Za-z0-9+/]*={0,2}$/.test(data) === false) throw new ChatRefused('project.imageNotEncoded', 'The image is not valid base64');
  const bytes = Buffer.from(data, 'base64');
  if (bytes.length === 0) throw new ChatRefused('project.imageEmpty', 'The image is empty');
  if (bytes.length > MAX_ICON_BYTES) throw new ChatRefused('project.imageTooLarge', `The image is ${bytes.length} bytes; an icon may hold at most ${MAX_ICON_BYTES}`, { bytes: bytes.length, max: MAX_ICON_BYTES });
  if (startsWith(bytes, formats[mime].magic) === false) throw new ChatRefused('project.imageNotAllowed', `The image is not the ${mime} it says it is; only PNG and JPEG icons are kept`, { mime });
  return bytes;
}

/** Writes the image under a name made here and answers it; the file appears whole or not at all. */
export function storeIcon(mime: IconMime, bytes: Buffer, home: string): string {
  const folder = sessionsPlacesOf(home).icons;
  const name = `${randomUUID()}.${formats[mime].extension}`;
  const temporary = join(folder, `${name}.${process.pid}.tmp`);
  mkdirSync(folder, { recursive: true });
  try {
    writeFileSync(temporary, bytes, { mode: 0o600 });
    renameSync(temporary, join(folder, name));
  } catch (error) {
    rmSync(temporary, { force: true });
    throw error;
  }
  return name;
}

/** Deletes the stored image `name`; a name this service did not make, or a file already gone, is left alone. A file that cannot be deleted is logged, not fatal: the entry no longer names it. */
export function deleteIcon(name: string, home: string): void {
  if (storedName.test(name) === false) return;
  try {
    rmSync(join(sessionsPlacesOf(home).icons, name), { force: true });
  } catch (error) {
    log.error('could not delete the image of a project icon', error);
  }
}

/** The stored image `name` with its type, or null when it is not a name this service made, the file is gone or it no longer holds a PNG or JPEG. */
export function readIcon(name: string, home: string): { mime: IconMime; data: string } | null {
  if (storedName.test(name) === false) return null;
  let bytes: Buffer;
  try {
    bytes = readFileSync(join(sessionsPlacesOf(home).icons, name));
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return null;
    throw error;
  }
  const mime = (Object.keys(formats) as IconMime[]).find((candidate) => startsWith(bytes, formats[candidate].magic));
  return mime === undefined || bytes.length > MAX_ICON_BYTES ? null : { mime, data: bytes.toString('base64') };
}
