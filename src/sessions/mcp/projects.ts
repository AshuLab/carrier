import { statSync } from 'node:fs';
import { basename } from 'node:path';
import { z } from 'zod';
import { expandHome } from '../../config/places.ts';
import { readProjectsFile, type ProjectEntry } from '../../config/projects.ts';
import { defineTool } from '../mcp.ts';
import { refusal } from '../project-edits.ts';
import { ChatRefused } from '../runner.ts';
import { inRepository } from '../snapshot.ts';
import { hostInput, ownHostOnly } from './host.ts';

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
  const byFolder = file.projects.filter((entry) => folderOf(entry) === project);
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

/** The projects registered on this host, read from `projects.json` at each call (ADR 0104): what a project is named, where it is, its tags, whether it is a repository and whether its folder is still there. A hidden one is left out. */
export const projectList = defineTool({
  name: 'project_list',
  description:
    'Lists the projects registered on this host, each with its name, folder, tags, repository (whether the folder is a git repository) and folderPresent (false when the folder no longer exists). ' +
    'A project the person tucked away is not listed. host is optional and takes only this session\'s own host.',
  access: 'readsAsSession',
  // the list is for `session_create`'s `project`: where that is not offered (a provider run, a mode that does not delegate) the list is not either
  delegation: true,
  input: z.strictObject({ host: hostInput }),
  handler: ({ host }, { sessions }) => {
    ownHostOnly(host, sessions.host);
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
