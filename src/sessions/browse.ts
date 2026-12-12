import { existsSync } from 'node:fs';
import { readdir, stat } from 'node:fs/promises';
import { homedir, hostname } from 'node:os';
import { dirname, isAbsolute, join, resolve } from 'node:path';
import { carrierHome, expandHome, serverIdPathOf } from '../config/places.ts';
import { readServerId } from '../connection/access/identity.ts';
import { readProjectsFile, type ProjectEntry } from '../config/projects.ts';
import type { Git } from './git.ts';
import { refusal } from './project-edits.ts';
import { readIcon, type IconMime } from './project-icons.ts';
import { projectsFolder } from './projects.ts';
import { projectsDigest } from './projects-rev.ts';
import { ChatRefused } from './runner.ts';
import { resolveOrigin } from './workspace.ts';

// What the app's folder chooser and project list ask of the host instead of reading its disk (`hostInfo`, `listProjects`, `listDirectory`, `getProjectIconImage`): all read-only.

const MAX_ENTRIES = 2000;
const GIT_PARALLEL = 8;

/** Where the host is: the home of the user it runs as, where clones and new projects go by default, its Carrier folder and its name, and the id of its server (`GET /info`'s `serverId`; null while `carrier server` never ran in that folder), which tells a client that two hosts are one server. */
export function hostInfo() {
  return { home: homedir(), projectsFolder: projectsFolder(), carrierFolder: carrierHome(), hostname: hostname(), serverId: readServerId(serverIdPathOf()) };
}

export type ListedProject = ProjectEntry & { status: 'ok' | 'notFound'; isGit: boolean; repo: string | null };

const isFolder = async (path: string) => (await stat(path).catch(() => undefined))?.isDirectory() === true;

/** Every entry of `projects.json` as the file has it, with `rev` (the revision of the list, ADR 0081) and what the host reads from each folder each time: `status` (`notFound` when the folder is gone), `isGit` (it has a `.git`) and `repo`, the `owner/name` of a GitHub `origin` (an ssh alias of GitHub counts, as in `workspace`). */
export async function listProjects(git: Git, home = carrierHome()): Promise<{ rev: string; projects: ListedProject[] }> {
  const loaded = readProjectsFile(home);
  if (loaded.ok === false) throw refusal(loaded.errors[0]!);
  const projects: ListedProject[] = [];
  for (let from = 0; from < loaded.projects.length; from += GIT_PARALLEL) {
    projects.push(
      ...(await Promise.all(
        loaded.projects.slice(from, from + GIT_PARALLEL).map(async (entry) => {
          const folder = expandHome(entry.path);
          const isGit = existsSync(join(folder, '.git'));
          const url = isGit ? await git.run(folder, ['remote', 'get-url', 'origin']) : undefined;
          const found = url?.ok === true ? await resolveOrigin(git, url.out) : null;
          return { ...entry, status: (await isFolder(folder)) ? ('ok' as const) : ('notFound' as const), isGit, repo: found === null ? null : `${found.owner}/${found.name}` };
        }),
      )),
    );
  }
  return { rev: projectsDigest(projects.map(({ repo: _repo, ...seen }) => seen)), projects };
}

/** `{ image }`: the icon image of the project at `path` (an entry of `projects.json`, exact) as the service keeps it, or null when it has none or its file is gone. */
export function getProjectIconImage({ path }: { path: string }, home = carrierHome()): { image: { mime: IconMime; data: string } | null } {
  const loaded = readProjectsFile(home);
  if (loaded.ok === false) throw refusal(loaded.errors[0]!);
  const entry = loaded.projects.find((candidate) => candidate.path === path);
  if (entry === undefined) throw new ChatRefused('project.missing', `No project has the path ${path}`, { path });
  return { image: entry.icon?.image === undefined ? null : readIcon(entry.icon.image, home) };
}

const unreadable = () => new ChatRefused('folder.unreadable', 'That folder cannot be read');
const denied = (error: unknown) => ['EACCES', 'EPERM'].includes((error as NodeJS.ErrnoException).code ?? '');

/** The folders inside `path` (`~` is the host's home), for a folder chooser: sorted by name without regard to case, symlinks to folders followed, at most 2000. Relative, missing, not a folder and unreadable paths are refused. */
export async function listDirectory({ path }: { path: string }) {
  const expanded = expandHome(path);
  if (isAbsolute(expanded) === false) throw new ChatRefused('folder.notAbsolute', 'The folder must be an absolute path');
  const folder = resolve(expanded);
  let names: string[];
  try {
    if ((await stat(folder)).isDirectory() === false) throw new ChatRefused('folder.notDirectory', 'That path is not a folder');
    names = (await readdir(folder, { withFileTypes: true })).flatMap((entry) => (entry.isDirectory() || entry.isSymbolicLink() ? [entry.name] : []));
  } catch (error) {
    if (error instanceof ChatRefused) throw error;
    throw denied(error) ? unreadable() : new ChatRefused('folder.missing', 'That folder does not exist');
  }
  const folders: string[] = [];
  for (const name of names) if (await isFolder(join(folder, name))) folders.push(name);
  folders.sort((a, b) => (a.toLowerCase() < b.toLowerCase() ? -1 : a.toLowerCase() > b.toLowerCase() ? 1 : a < b ? -1 : 1));
  const entries = folders.slice(0, MAX_ENTRIES).map((name) => ({ name, path: join(folder, name), git: existsSync(join(folder, name, '.git')), hidden: name.startsWith('.') }));
  return { path: folder, parent: dirname(folder) === folder ? null : dirname(folder), entries, truncated: folders.length > MAX_ENTRIES };
}
