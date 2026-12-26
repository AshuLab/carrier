import type { ChangeEvent } from 'react';

/** The files picked in a field, as the core reads them. The field is emptied, so that the same file can be picked again. */
export function pickedFiles({ target }: ChangeEvent<HTMLInputElement>) {
  const files = [...(target.files ?? [])].map((file) => ({ name: file.name, size: file.size, read: async (from: number, to: number) => new Uint8Array(await file.slice(from, to).arrayBuffer()) }));
  target.value = '';
  return files;
}
