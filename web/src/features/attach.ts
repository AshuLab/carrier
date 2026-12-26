import type { ChangeEvent } from 'react';
import { localFile } from '../platform/local-file.ts';

/** The files picked in a field, as the core reads them. The field is emptied, so that the same file can be picked again. */
export function pickedFiles({ target }: ChangeEvent<HTMLInputElement>) {
  const files = [...(target.files ?? [])].map(localFile);
  target.value = '';
  return files;
}
