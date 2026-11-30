import { defaults, loadConfig } from '../../config/load.ts';
import { loadProviders } from '../../config/providers.ts';
import type { Config } from '../../config/schema.ts';
import type { AIProvider, Extra, Failover, Identity, Role, RoleSkills } from './build-config.ts';
import { tilde } from './summary.ts';

/** What an existing config already says, to start from when editing it. */
export type Prior = {
  repos: string[];
  providers: Record<string, AIProvider>;
  failover?: Failover;
  orchestrator?: Identity;
  author: Role;
  reviewer: Role;
  extraReviewers?: Extra[];
  leadReviewer?: Role;
  /** The file's global `skills` over Solve's: what a role takes without a skill of its own, which a typed name equal to it is not written over. Only a file read has it. */
  globalSkills?: Config['skills'];
};

type RoleEntry = Omit<Config['agents']['author'], 'skills'> & { skills?: { ship?: string; fix?: string; review?: { review?: string; publish?: string | null }; lead?: { review?: string; publish?: string | null } } };

/** The skills a role's own entry names, flat by stage; the author's are `ship` and `fix`, the lead's sit under `lead` and every other role's under `review`. */
function skillsOf(entry: RoleEntry, group?: 'review' | 'lead'): RoleSkills | undefined {
  const own = group === undefined ? { ship: entry.skills?.ship, fix: entry.skills?.fix } : (entry.skills?.[group] ?? {});
  const named = Object.fromEntries(Object.entries(own).filter(([, name]) => name !== undefined));
  return Object.keys(named).length > 0 ? (named as RoleSkills) : undefined;
}

/** `raw` is the parsed `engine.json`, `rawProviders` the parsed `providers.json` (`{}` when there is none). A file that does not validate gives its first error, with its path. */
export function priorFrom(raw: unknown, rawProviders: unknown): Prior | { error: string } {
  const accounts = loadProviders(rawProviders);
  if (!accounts.ok) return { error: `providers.json ${accounts.errors[0]!.path}: ${accounts.errors[0]!.message}` };
  const loaded = loadConfig(defaults, raw, accounts.providers);
  if (!loaded.ok) return { error: `${loaded.errors[0]!.path}: ${loaded.errors[0]!.message}` };
  const { config } = loaded;
  const role = (r: RoleEntry, group?: 'review' | 'lead'): Role => {
    const skills = skillsOf(r, group);
    return { identity: config.profiles[r.profile]!, provider: r.provider, model: r.model, ...(r.effort && { effort: r.effort }), ...(r.persona && { persona: r.persona }), ...(skills && { skills }) };
  };
  // The loader makes a folder absolute; written back with `~` it stays portable.
  const providers = Object.fromEntries(Object.entries(config.providers).map(([name, p]) => [name, p.configDir ? { ...p, configDir: tilde(p.configDir) } : p]));
  return {
    repos: config.repos.map((r) => r.name),
    providers,
    ...(config.failover && { failover: config.failover }),
    orchestrator: config.profiles[config.orchestratorProfile]!,
    globalSkills: config.skills,
    author: role(config.agents.author),
    reviewer: role(config.agents.reviewer, 'review'),
    ...(config.agents.extraReviewers && {
      extraReviewers: Object.entries(config.agents.extraReviewers).map(([key, extra]) => ({ key, name: extra.name, type: extra.type, role: role(extra, 'review'), ...(extra.failover && { failover: extra.failover }) })),
    }),
    ...(config.agents.leadReviewer ? { leadReviewer: role(config.agents.leadReviewer, 'lead') } : {}),
  };
}
