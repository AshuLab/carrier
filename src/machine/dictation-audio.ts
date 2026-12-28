import { closeSync, existsSync, mkdirSync, openSync, readdirSync, readSync, rmSync, statSync, writeSync } from 'node:fs';
import { join } from 'node:path';
import { HEARING_RATE } from '../audio/engines/engine.ts';

const HEADER = 44;
/** What is answered at once: some 15 seconds. */
const PIECE = 480_000;
const DAY_MS = 86_400_000;

/** The header of a WAV of 16-bit mono samples that take so many bytes. */
function wavHeader(bytes: number): Buffer {
  const header = Buffer.alloc(HEADER);
  header.write('RIFF', 0);
  header.writeUInt32LE(HEADER - 8 + bytes, 4);
  header.write('WAVEfmt ', 8);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20); // PCM
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(HEARING_RATE, 24);
  header.writeUInt32LE(HEARING_RATE * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36);
  header.writeUInt32LE(bytes, 40);
  return header;
}

/** The recording of each dictation, a WAV named for its id that only the user reads. */
export function dictationAudio(folder: string) {
  const pathOf = (id: string) => join(folder, `${id}.wav`);
  const files = () => (existsSync(folder) ? readdirSync(folder).filter((name) => name.endsWith('.wav')) : []);
  const withFile = <Result>(id: string, flags: string, act: (file: number, size: number) => Result): Result => {
    const file = openSync(pathOf(id), flags, 0o600);
    try {
      return act(file, statSync(pathOf(id)).size);
    } finally {
      closeSync(file);
    }
  };
  return {
    /** The dictations that have one. */
    ids: () => new Set(files().map((name) => name.slice(0, -'.wav'.length))),
    onDisk: () => {
      const sizes = files().map((name) => statSync(join(folder, name)).size);
      return { files: sizes.length, bytes: sizes.reduce((sum, size) => sum + size, 0) };
    },
    /** Adds sound after the one there is; the file can be played after each piece. */
    add: (id: string, sound: Buffer): void => {
      mkdirSync(folder, { recursive: true, mode: 0o700 });
      withFile(id, existsSync(pathOf(id)) ? 'r+' : 'wx+', (file, size) => {
        const before = Math.max(0, size - HEADER);
        writeSync(file, sound, 0, sound.length, HEADER + before);
        writeSync(file, wavHeader(before + sound.length), 0, HEADER, 0);
      });
    },
    /** A piece from a byte of the sound on, and how long all of it is; undefined when there is none. */
    read: (id: string, from: number): { sound: Buffer; bytes: number } | undefined => {
      if (existsSync(pathOf(id)) === false) return undefined;
      return withFile(id, 'r', (file, size) => {
        const bytes = Math.max(0, size - HEADER);
        const sound = Buffer.alloc(Math.max(0, Math.min(PIECE, bytes - from)));
        readSync(file, sound, 0, sound.length, HEADER + from);
        return { sound, bytes };
      });
    },
    remove: (id: string) => rmSync(pathOf(id), { force: true }),
    /** Deletes the ones recorded more than so many days ago, or every one. */
    clear: (days?: number, now = Date.now()): void => {
      for (const name of files()) {
        const path = join(folder, name);
        if (days === undefined || now - statSync(path).mtimeMs > days * DAY_MS) rmSync(path, { force: true });
      }
    },
  };
}
export type DictationAudio = ReturnType<typeof dictationAudio>;
