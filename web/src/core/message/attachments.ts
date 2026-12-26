import type { HostConnection } from '../host/host.ts';

// The files that go with a message. Each is copied to the host as soon as it is attached, and the message names the copies by their path there (`src/sessions/attachments.ts` reads the same block).

const heading = 'Attached files:';
const CHUNK_BYTES = 32 * 1024;
/** The host sweeps a copy a day after it arrives, so one this old is made again before it is sent. */
const STALE_MS = 12 * 60 * 60 * 1000;

/** A file of the person's machine, whatever gives it. */
export type LocalFile = { name: string; size: number; read(from: number, to: number): Promise<Uint8Array> };
export type AttachedFile = {
  id: string;
  name: string;
  size: number;
  /** The bytes the host has. */
  sent: number;
  /** The copy on the host, once it is whole. */
  copy?: { id: string; path: string };
  problem?: Error;
};

export const uploading = (file: AttachedFile) => file.copy === undefined && file.problem === undefined;

export function messageWith(text: string, files: AttachedFile[]): string {
  const lines = files.flatMap((file) => (file.copy === undefined ? [] : [`- ${file.copy.path}`]));
  return lines.length === 0 ? text : `${text}\n\n${heading}\n${lines.join('\n')}`.trim();
}

/** A message the host gave back, in its words and its files: only the copies that still wait for a message are files again. */
export function splitMessage(message: string): { text: string; files: AttachedFile[] } {
  const whole = `\n\n${message}`; // a message of files alone begins with its block
  const at = whole.lastIndexOf(`\n\n${heading}\n`);
  if (at < 0) return { text: message, files: [] };
  const lines = whole.slice(at + heading.length + 3).split('\n');
  const files = lines.flatMap((line) => {
    const [, path, id, name] = /^- (\/.*\/sessions\/pending\/([\w-]+)\/([^/]+))$/.exec(line) ?? [];
    return path && id && name ? [{ id, name, size: 0, sent: 0, copy: { id, path } }] : [];
  });
  return files.length === lines.length ? { text: whole.slice(2, at), files } : { text: message, files: [] };
}

/** Copies the files of a message box to the host, one at a time. `files` and `set` are the box's own list. */
export function attachments(host: HostConnection, files: () => AttachedFile[], set: (files: AttachedFile[]) => void) {
  const sources = new Map<string, { file: LocalFile; at: number }>();
  let queue = Promise.resolve();

  const there = (id: string) => files().some((file) => file.id === id);
  const change = (id: string, next: Partial<AttachedFile>) => set(files().map((file) => (file.id === id ? { ...file, ...next } : file)));
  const discard = (attachment: string) => void host.ask('discardAttachment', { attachment }).catch(() => {}); // the host sweeps what is left behind

  const upload = async (id: string, { file }: { file: LocalFile }) => {
    if (there(id) === false) return;
    let attachment: string | undefined;
    try {
      ({ attachment } = await host.ask('beginAttachment', { name: file.name, size: file.size }));
      for (let offset = 0; offset < file.size && there(id); offset += CHUNK_BYTES) {
        const bytes = await file.read(offset, Math.min(offset + CHUNK_BYTES, file.size));
        const { received } = await host.ask('putAttachmentChunk', { attachment, offset, data: btoa(String.fromCharCode(...bytes)) });
        change(id, { sent: received });
      }
      if (there(id) === false) return discard(attachment);
      const { path } = await host.ask('finishAttachment', { attachment });
      if (there(id) === false) return discard(attachment);
      sources.set(id, { file, at: Date.now() });
      change(id, { copy: { id: attachment, path } });
    } catch (error) {
      if (attachment !== undefined) discard(attachment);
      change(id, { problem: error as Error });
    }
  };
  const begin = (id: string) => {
    const source = sources.get(id);
    if (source === undefined) return;
    change(id, { sent: 0, copy: undefined, problem: undefined });
    queue = queue.then(() => upload(id, source));
  };

  return {
    attach: (added: LocalFile[]) => {
      for (const id of sources.keys()) if (there(id) === false) sources.delete(id);
      for (const file of added) {
        const id = crypto.randomUUID();
        sources.set(id, { file, at: Date.now() });
        set([...files(), { id, name: file.name, size: file.size, sent: 0 }]);
        begin(id);
      }
    },
    remove: (id: string) => {
      const copy = files().find((file) => file.id === id)?.copy;
      sources.delete(id);
      set(files().filter((file) => file.id !== id));
      if (copy !== undefined) discard(copy.id);
    },
    /** The files themselves, to attach them somewhere else; not the ones of a draft, which are only on the host. */
    sources: () => files().flatMap(({ id }) => sources.get(id)?.file ?? []),
    /** Sends again a file that failed. */
    retry: begin,
    /** Makes again the copies the host may have swept, and waits for every file. */
    settle: async () => {
      for (const { id, copy } of files()) if (copy !== undefined && Date.now() - (sources.get(id)?.at ?? Date.now()) > STALE_MS) begin(id);
      await queue;
    },
  };
}
export type Attachments = ReturnType<typeof attachments>;
