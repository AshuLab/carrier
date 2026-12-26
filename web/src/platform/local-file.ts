import type { LocalFile } from '../core/message/attachments.ts';

/** A file of the browser as the core reads it. */
export const localFile = (file: File): LocalFile => ({ name: file.name, size: file.size, read: async (from, to) => new Uint8Array(await file.slice(from, to).arrayBuffer()) });
