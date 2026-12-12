import { lstatSync, realpathSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, resolve, sep } from 'node:path';
import { carrierHome, expandHome } from '../config/places.ts';
import { readProjectsFile } from '../config/projects.ts';
import { realOfNearest } from './folder.ts';
import { refusal } from './project-edits.ts';
import { projectsFolder } from './projects.ts';
import { ChatRefused } from './runner.ts';

// What must hold before the folder of a project is deleted from the host's disk. Every check refuses with a code of its own; nothing here touches the disk but to read.
// What is left to check after these (unsaved work, open sessions) is read from git and the sessions database, in `sessions.ts`.

/** What a project's folder may be before it is deleted: only what Carrier made, and only where Carrier makes it. */
const madeByCarrier = new Set(['cloned', 'created']);

/** `parent`'s real path holds `child`'s strictly below it. */
const below = (parent: string, child: string) => child.startsWith(parent.endsWith(sep) ? parent : parent + sep) && child !== parent;

/**
 * The real path of the folder of the project at `path` (an entry of `projects.json`, exact), or a `ChatRefused` that says why it is not to be deleted:
 * the entry is not there (`project.missing`), was not cloned or created by Carrier (`project.notMadeByCarrier`), its folder is gone (`project.folderMissing`), is not a folder
 * (`folder.notDirectory`) or is itself a symbolic link (`project.folderIsLink`); its real path, symbolic links resolved, is `/`, the user's home or a folder above it (`project.folderProtected`), is under a projects folder that is the root (`project.projectsFolderIsRoot`),
 * is the projects folder (`project.isProjectsFolder`) or is not strictly inside it (`project.outsideProjectsFolder`); or another project's folder is inside it (`project.containsProject`).
 */
export function checkDeletableProject(path: string, home = carrierHome()): string {
  const loaded = readProjectsFile(home);
  if (loaded.ok === false) throw refusal(loaded.errors[0]!);
  const entry = loaded.projects.find((candidate) => candidate.path === path);
  if (entry === undefined) throw new ChatRefused('project.missing', `No project has the path ${path}`, { path });
  if (madeByCarrier.has(entry.origin) === false) throw new ChatRefused('project.notMadeByCarrier', `${path} was not cloned or created by Carrier, so Carrier does not delete its folder`, { path });
  const listed = resolve(expandHome(entry.path));
  let stat;
  try {
    stat = lstatSync(listed);
  } catch {
    throw new ChatRefused('project.folderMissing', `The folder of ${path} is already gone; remove the project instead`, { path });
  }
  if (stat.isSymbolicLink()) throw new ChatRefused('project.folderIsLink', `${path} is a link, not a folder Carrier made, so it was left as it is`, { path });
  if (stat.isDirectory() === false) throw new ChatRefused('folder.notDirectory', 'That path is not a folder');
  const real = realpathSync(listed);
  const realHome = realOfNearest(homedir());
  if (dirname(real) === real || real === realHome || below(real, realHome)) throw new ChatRefused('project.folderProtected', `${real} is the root, the home folder or a folder that holds it, so Carrier does not delete it`, { folder: real });
  const root = realOfNearest(projectsFolder());
  if (dirname(root) === root) throw new ChatRefused('project.projectsFolderIsRoot', 'The projects folder is the root of the disk, so nothing in it is deleted');
  if (real === root) throw new ChatRefused('project.isProjectsFolder', `${real} is the projects folder itself, never deleted`, { folder: real });
  if (below(root, real) === false) throw new ChatRefused('project.outsideProjectsFolder', `${real} is not inside the projects folder (${root}), so Carrier does not delete it`, { folder: real, projectsFolder: root });
  const holds = loaded.projects.find((other) => other !== entry && (realOfNearest(resolve(expandHome(other.path))) === real || below(real, realOfNearest(resolve(expandHome(other.path))))));
  if (holds !== undefined) throw new ChatRefused('project.containsProject', `The project ${holds.path} lies inside this folder, so it was not deleted`, { path, other: holds.path });
  return real;
}
