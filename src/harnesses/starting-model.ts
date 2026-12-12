import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import type { efforts } from '../config/schema.ts';
import type { HarnessName } from './names.ts';
import type { LocalProvider } from './local.ts';

// What a role starts on when nothing says otherwise: the one rule `carrier init` and the app's Fleet setup share, with no prompt in it.

/** The Antigravity model a role starts on, with its effort already in the id. The one place it is written: update it by hand when `agy models` stops listing it. */
export const antigravityModel = 'gemini-4-hydrogen-high';

type Effort = (typeof efforts)[number];
type Listed = { value: string }[];
type Maybe<T> = T | Promise<T>;

/** What the rule reads from the machine, replaceable for tests. */
export type StartingSource = {
  /** The model Codex has in its own `config.toml`. */
  codexModel: () => string | undefined;
  /** The models Codex itself lists as available (its local cache); empty when it has none. */
  codexModels: () => Listed;
  /** The models `agy models` lists; empty when it cannot. */
  agyModels: () => Maybe<Listed>;
};

const codexHome = () => process.env.CODEX_HOME ?? join(homedir(), '.codex');

/** The `model` of Codex's `config.toml`, when it names one. */
export function readCodexModel(): string | undefined {
  try {
    return /^model\s*=\s*"([^"]+)"/m.exec(readFileSync(join(codexHome(), 'config.toml'), 'utf8'))?.[1];
  } catch {
    return undefined;
  }
}

/** The models Codex lists to choose from (`models_cache.json`); none when it has no cache yet, so the model is typed. */
export function readCodexModels(): { value: string; label: string; hint?: string }[] {
  try {
    const cache = JSON.parse(readFileSync(join(codexHome(), 'models_cache.json'), 'utf8')) as { models?: { slug?: string; description?: string; visibility?: string }[] };
    return (cache.models ?? []).flatMap((m) => (m.visibility === 'list' && m.slug ? [{ value: m.slug, label: m.slug, ...(m.description !== undefined && { hint: m.description }) }] : []));
  } catch {
    return [];
  }
}

/** The model and effort a role starts on. Claude: `sonnet` at `high`. Codex: the model in its own `config.toml`, else the first it lists, at `high`. Antigravity: `antigravityModel`, else the first `agy models` lists, with no effort (it is in the id). A local server: its first model. No model when there is none to start from: it is typed. */
export async function startingModel(harness: HarnessName, provider: LocalProvider | undefined, locals: Partial<Record<LocalProvider, string[]>>, source: StartingSource): Promise<{ model?: string; effort?: Effort }> {
  const effort = harness === 'agy' ? {} : { effort: 'high' as const };
  if (provider) return { ...(locals[provider]?.[0] && { model: locals[provider][0] }), ...effort };
  if (harness === 'claude') return { model: 'sonnet', ...effort };
  if (harness === 'codex') {
    const model = source.codexModel() ?? source.codexModels()[0]?.value;
    return { ...(model && { model }), ...effort };
  }
  const listed = await source.agyModels();
  return { model: listed.length === 0 || listed.some((m) => m.value === antigravityModel) ? antigravityModel : listed[0]!.value };
}

/** What a role is offered first among `values` (accounts, or GitHub profiles as `gh` and `forge:<agent>`): the one it has now when it is still there, else the first that is not `other`'s, so the Reviewer is on another account than the Author when there is one. */
export function defaultChoice(values: readonly string[], other?: string, current?: string): string {
  return [current, values.find((value) => value !== other)].find((value) => value !== undefined && values.includes(value)) ?? values[0]!;
}
