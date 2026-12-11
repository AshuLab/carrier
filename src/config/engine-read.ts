import { readFileSync, statSync } from 'node:fs';
import { carrierHome, engineConfigPathOf } from './places.ts';
import { checkedConfig, isObject, refuse } from './engine-edit.ts';
import { defaults } from './load.ts';
import type { Config } from './schema.ts';

/** `engine.json` holds a few repos and roles; a file bigger than this is not read. */
export const MAX_ENGINE_FILE_BYTES = 1024 * 1024;

/** What a client shows of the engine's config: the whole config as the engine loads it (the defaults in, `orchestratorProfile` as the engine takes it), without `providers`, which `providers` answers. */
export type EngineConfigView = Omit<Config, 'providers'>;
/** With no `engine.json` (Carrier is not set up there), only what has a built-in default: the roles and profiles are not there to be shown. */
export type EngineConfigDefaults = Pick<EngineConfigView, 'pollIntervalMinutes' | 'labels' | 'finishedWindowDays' | 'logLevel' | 'skills' | 'limits'> & { repos: []; profiles: Record<string, never> };

/**
 * `engine.json` as the engine would load it now (`getEngineConfig`): the engine's own schema over the defaults, with the accounts of `providers.json` and the projects of `projects.json`, the way `carrier start` does.
 * The engine's schema refuses a wrong value, it never falls back to a default for it, so a file that does not load is refused with `config.problem` (the key path and the kind, as a write refuses it) and nothing is shown that the engine would not run on.
 * A file that is not there is `exists: false` and the built-in defaults, not an error: only Fleet's setup makes it (`createEngineConfig`, ADR 0088).
 */
export function readEngineConfig(folder = carrierHome()): { exists: false; config: EngineConfigDefaults } | { exists: true; config: EngineConfigView } {
  const file = engineConfigPathOf(folder);
  let text: string;
  try {
    const { size } = statSync(file);
    if (size > MAX_ENGINE_FILE_BYTES) throw new RangeError('too large');
    text = readFileSync(file, 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') {
      const { pollIntervalMinutes, labels, finishedWindowDays, logLevel, skills, limits } = defaults;
      return { exists: false, config: { pollIntervalMinutes, labels, finishedWindowDays, logLevel: logLevel as EngineConfigDefaults['logLevel'], skills, limits, repos: [], profiles: {} } };
    }
    if (error instanceof RangeError) throw refuse('(file)', 'tooLarge', `${file} is more than ${MAX_ENGINE_FILE_BYTES / 1024 / 1024} MiB, which is not an engine config`);
    throw refuse('(file)', 'unreadable', `${file} cannot be read`);
  }
  let user: unknown;
  try {
    user = JSON.parse(text);
  } catch {
    throw refuse('(file)', 'notJson', `${file} is not valid JSON`);
  }
  if (isObject(user) === false) throw refuse('(file)', 'notAnObject', `${file} is not a JSON object`);
  const { providers: _accounts, ...config } = checkedConfig(user as Record<string, unknown>, folder);
  return { exists: true, config };
}
