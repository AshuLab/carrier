import type { LocalProvider } from '../harnesses/local.ts';
import { startingModel, type StartingSource } from '../harnesses/starting-model.ts';
import { withEngineOutcome } from '../sessions/engine-reload.ts';
import { buildConfig, type Identity } from '../terminal/wizard/build-config.ts';
import { createEngineConfig, refuse, reposProblem } from './engine-edit.ts';
import { engineConfigPathOf } from './places.ts';
import { providersProblem, readProvidersFile } from './providers.ts';

/** What Fleet's setup chooses for a role: who it signs as and which account runs it. The model and the effort are the harness's starting ones. */
export type FleetRole = { identity: Identity; provider: string };
export type EngineCreateInput = { author: FleetRole; reviewer: FleetRole; leadReviewer?: FleetRole | undefined; repos: string[] };
/** What the starting model reads from the machine, and the models a local server has now (none when it does not answer). */
export type EngineCreateSource = StartingSource & { localModels: (kind: LocalProvider) => Promise<string[]> };

/**
 * Makes `engine.json` from the setup's choices (ADR 0088), as `carrier init` would with its defaults: the Orchestrator signs as the Author, there are no extra reviewers, failover, skills or personas.
 * Refused, with nothing written, when the file is there, an account is not in `providers.json`, an account has no model to start from or a repo is not a project.
 */
export async function engineCreateRequest(input: EngineCreateInput, folder: string, source: EngineCreateSource) {
  const accounts = readProvidersFile(folder);
  if (accounts.ok === false) throw refuse('(providers.json)', 'invalid', providersProblem(folder, accounts.errors));
  reposProblem(input.repos);
  const role = async (slot: 'author' | 'reviewer' | 'leadReviewer', { identity, provider }: FleetRole) => {
    const account = Object.hasOwn(accounts.providers, provider) ? accounts.providers[provider] : undefined;
    if (account === undefined) throw refuse(`agents.${slot}.provider`, 'invalid', `${provider} is not an account of providers.json, so nothing was written`);
    const locals = account.provider === undefined ? {} : { [account.provider]: await source.localModels(account.provider) };
    const { model, effort } = await startingModel(account.harness, account.provider, locals, source);
    if (model === undefined) throw refuse(`agents.${slot}.model`, 'empty', `${provider} has no model to start from, so nothing was written`);
    return { identity, provider, model, ...(effort && { effort }) };
  };
  const [author, reviewer, leadReviewer] = [await role('author', input.author), await role('reviewer', input.reviewer), input.leadReviewer && (await role('leadReviewer', input.leadReviewer))];
  const config = buildConfig({ repos: input.repos, author, reviewer, ...(leadReviewer && { leadReviewer }) });
  createEngineConfig(config, engineConfigPathOf(folder), folder);
  return withEngineOutcome({ saved: config }, folder);
}
