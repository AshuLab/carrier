import { statSync } from 'node:fs';
import { basename } from 'node:path';
import { z } from 'zod';
import { expandHome } from '../../config/places.ts';
import { readProjectsFile, type ProjectEntry } from '../../config/projects.ts';
import { defineTool } from '../mcp.ts';
import { refusal } from '../project-edits.ts';
import { ChatRefused } from '../runner.ts';
import { inRepository } from '../snapshot.ts';
import { hostInput } from './host.ts';

const folderOf = (entry: ProjectEntry) => expandHome(entry.path);
const nameOf = (entry: ProjectEntry) => entry.name ?? basename(folderOf(entry));
const folderPresent = (folder: string) => statSync(folder, { throwIfNoEntry: false })?.isDirectory() === true;

/**
 * The folder of the registered project `project` names (ADR 0104), read from `projects.json` now: an exact folder of any entry, hidden ones included, else a name of a listed one.
 * Anything that is no entry is refused, a folder that exists on disk too; so is a name two entries share (the folders are in the answer) and an entry whose folder is gone.
 */
export function resolveProject(project: string): string {
  const file = readProjectsFile();
  if (file.ok === false) throw refusal(file.errors[0]!);
  const byFolder = file.projects.filter((entry) => folderOf(entry) === expandHome(project)); // another host names a folder as this one wrote it, `~` and all
  const found = byFolder.length > 0 ? byFolder : file.projects.filter((entry) => entry.hidden !== true && nameOf(entry) === project);
  if (found.length === 0) throw new ChatRefused('project.unknown', `There is no registered project named or located at "${project}"; list them with project_list`, { project });
  // two entries that spell one folder (`~/x` and its expansion) are one project
  const folders = [...new Set(found.map(folderOf))];
  if (folders.length > 1) {
    throw new ChatRefused('project.ambiguous', `Several projects are named "${project}"; repeat the call with the folder of one as project: ${folders.join(', ')}`, { project, folders: folders.join(', ') });
  }
  const folder = folders[0]!;
  if (folderPresent(folder) === false) throw new ChatRefused('project.folderGone', `The folder of the project "${project}" is gone: ${folder}`, { project, folder });
  return folder;
}

const remoteProjects = z.object({ projects: z.array(z.object({ path: z.string().max(4096), name: z.string().max(4096).optional(), tags: z.array(z.string().max(4096)).max(1000).optional(), hidden: z.boolean().optional(), status: z.enum(['ok', 'notFound']), isGit: z.boolean() })).max(5000) });

/** The projects registered on this host, read from `projects.json` at each call (ADR 0104): what a project is named, where it is, its tags, whether it is a repository and whether its folder is still there. A hidden one is left out. */
export const projectList = defineTool({
  name: 'project_list',
  description:
    'Lists the projects registered on this host, each with its name, folder, tags, repository (whether the folder is a git repository) and folderPresent (false when the folder no longer exists). ' +
    'A project the person tucked away is not listed. host is optional: an allowed host of host_list (its name, or its id when two share it) lists that host\'s projects.',
  access: 'readsAsSession',
  // the list is for `session_create`'s `project`: where that is not offered (a provider run, a mode that does not delegate) the list is not either
  delegation: true,
  input: z.strictObject({ host: hostInput }),
  handler: ({ host }, { sessions }) => {
    const other = sessions.hosts.find(host);
    if (other !== undefined) {
      return sessions.hosts.ask(other, async (ask) => ({
        projects: (await ask('listProjects', remoteProjects)).projects
          .filter((entry) => entry.hidden !== true)
          // the folder stays as that host wrote it: `~` is its home, not this one's
          .map(({ path, name, tags = [], isGit, status }) => ({ name: name ?? basename(path), folder: path, tags, repository: isGit, folderPresent: status === 'ok' })),
      }));
    }
    const file = readProjectsFile();
    if (file.ok === false) throw refusal(file.errors[0]!);
    return {
      projects: file.projects
        .filter((entry) => entry.hidden !== true)
        .map((entry) => {
          const folder = folderOf(entry);
          return { name: nameOf(entry), folder, tags: entry.tags ?? [], repository: inRepository(folder), folderPresent: folderPresent(folder) };
        }),
    };
  },
});
