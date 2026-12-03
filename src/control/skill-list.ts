import { readObject, refuse } from '../config/engine-edit.ts';
import { providersProblem, readProvidersFile } from '../config/providers.ts';
import { entryOf, type Target } from '../config/role-edit.ts';
import type { Skills } from '../harnesses/skills.ts';
import type { SkillListReply } from './replies.ts';

/**
 * The skills of the account `target` (a role, or an extra reviewer by its key) runs on, as its harness lists them: the entry is read from `file` just now, so a change saved a moment ago counts.
 * A role or key the file does not hold, or a provider that is not an account of `providers.json`, is refused as a write is (`ConfigRefused`, naming it). `fresh` skips the kept answer.
 */
export async function skillListOf(target: Target, fresh: boolean, file: string, folder: string, skills: Skills): Promise<SkillListReply> {
  const entry = entryOf(readObject(file), target);
  const provider = typeof entry.provider === 'string' ? entry.provider : undefined;
  const read = readProvidersFile(folder);
  if (read.ok === false) throw refuse('(providers.json)', 'invalid', providersProblem(folder, read.errors));
  const at = typeof target === 'object' ? `agents.extraReviewers.${target.extraReviewer}.provider` : `agents.${target}.provider`;
  const account = provider !== undefined && Object.hasOwn(read.providers, provider) ? read.providers[provider] : undefined;
  if (provider === undefined || account === undefined) throw refuse(at, 'notAnAccount', `${provider === undefined ? 'The role has no provider' : `Provider “${provider}” is not an account of providers.json`}, so there is no skill list to read.`);
  const list = await skills.list(account.harness, account.configDir, { fresh });
  return { harness: account.harness, account: account.displayName ?? provider, skills: list.skills, approximate: list.approximate, at: list.at };
}
