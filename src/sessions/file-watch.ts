import { watch } from 'node:fs';
import { sep } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { GENERATED_FOLDERS } from './explorer.ts';

const log = createScopedLogger('sessions');

/** Whether a change at `path` (relative to the watched folder) is one the explorer never shows: anything under `.git`, or under a folder named like a generated one. */
export function isQuiet(path: string): boolean {
  return path.split(sep).some((segment) => segment.toLowerCase() === '.git' || GENERATED_FOLDERS.has(segment));
}

/**
 * Calls `changed` for every change under `folder` that the explorer could show, as the folder is watched recursively; it does not coalesce (the change hub does).
 * Answers what stops the watch, or undefined when the folder cannot be watched (gone, no permission): the panel then reads on its own.
 * ponytail: the OS reports what happens in a generated folder too and it is dropped here, so a build that writes thousands of files costs a callback each; a watch that skips them needs a tree walk per folder.
 */
export function watchFolder(folder: string, changed: () => void): (() => void) | undefined {
  try {
    const watcher = watch(folder, { recursive: true }, (_event, name) => {
      if (name === null || isQuiet(name.toString()) === false) changed();
    });
    // a folder removed under the watch ends it with an error: the panel finds out by reading
    watcher.on('error', (error) => {
      log.warn('the watch of a session folder failed', { error: String(error) });
      watcher.close();
    });
    return () => watcher.close();
  } catch (error) {
    log.warn('a session folder could not be watched', { error: String(error) });
    return undefined;
  }
}
