import { existsSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { carrierHome, expandHome } from '../config/places.ts';
import { readProjectsFile, type ProjectEntry } from '../config/projects.ts';
import { contentRevision } from './offers.ts';

/** What the app reads of a project without a git command: its entry and what the host sees of the folder. `listProjects` adds the `repo` of the `origin`, which is not part of the revision. */
export type ProjectSeen = ProjectEntry & { status: 'ok' | 'notFound'; isGit: boolean };

/**
 * The revision of the projects list (`listProjects` answers it as `rev`, and a notice of the topic `projects` carries it, [ADR 0081](../../docs/adr/server/0081-a-host-says-when-its-projects-change.md)): a short digest of the entries of
 * `projects.json` as the file has them and whether each folder is there and is a git repository. It is a digest of content and not a counter, so it is the same after the host restarts when nothing changed, and a hand edit of the file moves it.
 * The `origin` remote of a folder is read by git at each `listProjects` and is not in it: a change of that alone is found by the client's safety read.
 */
export function projectsDigest(projects: ProjectSeen[]): string {
  return contentRevision({ projects });
}

/** The revision of the file's projects now, with the folders looked at synchronously; a file that cannot be read has the revision of what is wrong with it, so fixing it moves it. Never throws: the change hub asks it after a write. */
export function projectsRev(home = carrierHome()): string {
  try {
    const read = readProjectsFile(home);
    if (read.ok === false) return contentRevision({ invalid: read.errors });
    return projectsDigest(
      read.projects.map((entry) => {
        const folder = expandHome(entry.path);
        return { ...entry, status: statSync(folder, { throwIfNoEntry: false })?.isDirectory() === true ? 'ok' : 'notFound', isGit: existsSync(join(folder, '.git')) };
      }),
    );
  } catch (error) {
    return contentRevision({ unreadable: error instanceof Error ? error.message : String(error) });
  }
}
