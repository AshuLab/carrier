import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { defaults, loadConfig } from './load.ts';
import { projectsPathOf } from './places.ts';

/** `loadConfig` over one object that still has `providers` in it: the accounts are split off, as they come from providers.json. */
export function loadWithProviders(config: Record<string, unknown>, hasProject?: (repo: string) => boolean) {
  const { providers = {}, ...file } = config;
  return loadConfig(defaults, file, providers as Record<string, never>, hasProject);
}

/** An `engine.json` the engine accepts with no `providers.json` (the default accounts), as `carrier init` writes it: no default value is in it, and keys the person set by hand are. */
export const validEngineFile = {
  repos: [{ name: 'AshuLab/carrier', skills: { ship: 'ship' } }, { name: 'acme/web', agents: { author: { model: 'opus' } } }],
  profiles: { 'author-bot': { kind: 'forge', agent: 'artanis-agent' }, 'reviewer-bot': { kind: 'gh' } },
  agents: {
    author: { profile: 'author-bot', provider: 'claude', model: 'm' },
    reviewer: { profile: 'reviewer-bot', provider: 'codex', model: 'm' },
  },
  limits: { maxReviews: 7, maxLeadRounds: 2 },
  orchestratorProfile: 'reviewer-bot',
  failover: { triggers: ['usage_limit'] },
};

/** A Carrier folder whose `projects.json` has one project per repo: a git folder inside `folder` whose `origin` is that repository. */
export function addProjects(folder: string, repos: string[]) {
  const projects = repos.map((repo) => {
    const path = join(folder, 'projects', repo);
    mkdirSync(path, { recursive: true });
    execFileSync('git', ['init', '--quiet', path]);
    execFileSync('git', ['-C', path, 'config', 'remote.origin.url', `https://github.com/${repo}.git`]);
    return { path, origin: 'added' };
  });
  writeFileSync(projectsPathOf(folder), JSON.stringify({ projects }));
}

/** The repos `validEngineFile` watches. */
export const validEngineRepos = validEngineFile.repos.map((repo) => repo.name);

/** `bun test` runs these tests too (ADR 0105); a few assume Node: a `HOME` changed after start, the process name `ps` shows, a stub script that needs `node` on the PATH. They are skipped under Bun. */
export const underBun = 'bun' in process.versions;
