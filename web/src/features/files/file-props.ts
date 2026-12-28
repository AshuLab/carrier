import type { LinkAction } from '../../core/files/links.ts';

/** What the panel does with a file beyond showing it. */
export type FileWays = {
  /** Puts a name in the message; absent where nothing can be written. */
  mention?(name: string): void;
  /** Shows it in its folder or opens it with the system's app; absent when the files are of another machine. `path` is inside the session's folder. */
  openHere?(how: Extract<LinkAction, { do: 'open' | 'show' }>['do'], path: string): void;
};
