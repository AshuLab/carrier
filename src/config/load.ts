import { defaultLabels } from '../orchestration/github.ts';
import type { Providers } from './providers.ts';
import { solveSkills } from './skills.ts';
import { configSchema, type Config } from './schema.ts';

export const defaults = {
  pollIntervalMinutes: 5,
  labels: defaultLabels,
  finishedWindowDays: 15,
  logLevel: 'info',
  skills: solveSkills,
  limits: {
    maxConcurrentEpics: 3,
    maxReviews: 5,
    maxLeadRounds: 3,
    maxExecutionRetries: 3,
    maxExecutionHours: 4,
    githubCallTimeoutSeconds: 30,
    autoResume: false,
    autoResumeMaxHours: 12,
  },
};

export type ConfigError = { path: string; message: string };

/** What a watched repository with no project is refused with, after its name (ADR 0062). */
export const notAProject = 'is not a project: add it as a project, then turn on its Carrier switch';
export type LoadResult = { ok: true; config: Config } | { ok: false; errors: ConfigError[] };

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

// Objects merge per field; anything else (scalars, arrays, mismatched types) is replaced as-is
// and left for the schema to reject.
function merge(base: unknown, override: unknown): unknown {
  if (!isObject(base) || !isObject(override)) return override;
  const result: Record<string, unknown> = { ...base };
  for (const [key, value] of Object.entries(override)) result[key] = merge(base[key], value);
  return result;
}

const movedKeys = ['option'];

/**
 * The config from the user's file merged over `base`, with the accounts `providers.json` declares (read by `loadProviders`; none without the file) where `config.providers` is.
 * With `hasProject` (`projectFinder` over `projects.json`) a `repos` entry that is not a project is refused; without it the entries are not looked at, as the doctor does to report them itself.
 */
export function loadConfig(base: unknown, user: unknown, providers: Providers = {}, hasProject?: (repo: string) => boolean): LoadResult {
  if (isObject(user) && 'providers' in user) {
    return { ok: false, errors: [{ path: 'providers', message: `accounts live in providers.json in the Carrier folder, not in engine.json (see docs/configuration.md)` }] };
  }
  if (isObject(user) && 'identities' in user) {
    return { ok: false, errors: [{ path: 'identities', message: `"identities" is gone: an epic is shared when its author and reviewer resolve to the same account, so there is nothing to set (see docs/configuration.md)` }] };
  }
  const merged = merge(base, user);
  const parsed = configSchema.safeParse(isObject(merged) ? { ...merged, providers } : merged);
  if (parsed.success) {
    const unwatchable = hasProject === undefined ? [] : parsed.data.repos.flatMap((repo, index): ConfigError[] => (hasProject(repo.name) ? [] : [{ path: `repos.${index}.name`, message: `${repo.name} ${notAProject}` }]));
    return unwatchable.length === 0 ? { ok: true, config: parsed.data } : { ok: false, errors: unwatchable };
  }
  return {
    ok: false,
    errors: parsed.error.issues.flatMap((issue): ConfigError[] => {
      const path = issue.path.join('.') || '(root)';
      if (issue.code === 'unrecognized_keys' && issue.path.includes('agents')) {
        const moved = issue.keys.filter((key) => movedKeys.includes(key));
        if (moved.length > 0) {
          return moved.map((key) => ({
            path: `${path}.${key}`,
            message: `"${key}" was replaced by "provider" and "model" directly on the agent (see docs/configuration.md)`,
          }));
        }
      }
      return [{ path, message: issue.message }];
    }),
  };
}
