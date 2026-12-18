import { existsSync, statSync } from 'node:fs';
import { basename, join } from 'node:path';
import { z } from 'zod';
import { expandHome } from '../../config/places.ts';
import { readProjectsFile } from '../../config/projects.ts';
import { defineTool } from '../mcp.ts';
import { refusal } from '../project-edits.ts';
import { hostInput, ownHostOnly } from './host.ts';

/** The projects registered on this host, read from `projects.json` at each call (ADR 0104): what a project is named, where it is, its tags, whether it is a repository and whether its folder is still there. A hidden one is left out. */
export const projectList = defineTool({
  name: 'project_list',
  description:
    'Lists the projects registered on this host, each with its name, folder, tags, repository (whether the folder is a git repository) and folderPresent (false when the folder no longer exists). ' +
    'A project the person tucked away is not listed. host is optional and takes only this session\'s own host.',
  access: 'readsAsSession',
  input: z.strictObject({ host: hostInput }),
  handler: ({ host }, { sessions }) => {
    ownHostOnly(host, sessions.host);
    const file = readProjectsFile();
    if (file.ok === false) throw refusal(file.errors[0]!);
    return {
      projects: file.projects
        .filter((entry) => entry.hidden !== true)
        .map((entry) => {
          const folder = expandHome(entry.path);
          return { name: entry.name ?? basename(folder), folder, tags: entry.tags ?? [], repository: existsSync(join(folder, '.git')), folderPresent: statSync(folder, { throwIfNoEntry: false })?.isDirectory() === true };
        }),
    };
  },
});
