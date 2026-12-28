import { existsSync } from 'node:fs';
import { accountUses } from '../config/providers-edit.ts';
import { providersPathOf } from '../config/places.ts';
import { readProvidersFile, type accountColors, type accountIcons, type Providers } from '../config/providers.ts';
import { detect, type Machine } from '../doctor/detect.ts';
import { accountHarnessNames, type AccountHarness } from '../harnesses/names.ts';
import { localKinds, type LocalProvider } from '../harnesses/local.ts';
import type { Clock } from '../orchestration/clock.ts';
import type { TextParams } from '../orchestration/text-params.ts';
import { ChatRefused } from './runner.ts';

/** What one account comes to. `unknown`: the check timed out, could not start or could not be read. */
type ToolState = 'ready' | 'missing' | 'signedOut' | 'unknown';

const PROBE_LIMIT_MS = 5_000;

export type ProvidersReply = {
  /**
   * `model`, `effort`, `provider`, `autoCompact`, `launchArgs` and `idleCompaction` are the editor's fields as the file has them, left out when it has none; `configDir` and `command` are absolute (`~` expanded, as the engine reads them).
   * `uses` says in words who names the account (a role, a repo's override, a failover list, an extra reviewer, a chat agent), as `removeAccount` refuses it; it is left out when `engine.json` or `sessions.json` cannot be read.
   * Nothing else of the file leaves: the schema is strict, so these are all its keys, and the text generators are `textGenerator`. `launchArgs` is what the person typed and can hold anything they put in an argument.
   */
  accounts: { name: string; harness: AccountHarness; displayName?: string; label?: string; icon?: (typeof accountIcons)[number]; color?: (typeof accountColors)[number]; model?: string; effort?: string; provider?: LocalProvider; command?: string; configDir?: string; autoCompact?: 'auto' | number; launchArgs?: string[]; idleCompaction?: boolean; uses?: string[]; found: boolean; path?: string; version?: string; state: ToolState }[];
  /** Whether `providers.json` is there: with no file the accounts are the default ones, one per harness, and an edit of one that is not in the file is refused. */
  fileExists: boolean;
  /** A harness whose CLI is found and no account has. */
  unadded: { harness: AccountHarness; path: string; version?: string }[];
  servers: { kind: LocalProvider; running: boolean; models: string[] }[];
  /** The text generator `providers.json` names, when it names one. */
  textGenerator?: { name: string; kind: LocalProvider; model: string };
  /** `providers.json` does not match: its first bad key and why, with no accounts. */
  problem?: { path: string; message: string; code: string; params: TextParams };
};

/** Resolves with `onTimeout()` when the probe has not answered by the limit; a probe that fails is the caller's to handle. */
function within<T>(clock: Clock, probe: Promise<T>, onTimeout: () => T): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const cancel = clock.after(PROBE_LIMIT_MS, async () => {
      try {
        resolve(onTimeout());
      } catch (error) {
        reject(error);
      }
    });
    probe.then(resolve, reject).finally(cancel);
  });
}

/** Who names each account, or undefined when `engine.json` or `sessions.json` cannot be read (a file that is there and does not parse). */
function whoUses() {
  try {
    return accountUses();
  } catch (error) {
    if (error instanceof ChatRefused === false) throw error;
    return undefined;
  }
}

/**
 * What the Mac has, for the app's Providers page: the accounts of `providers.json` (read now) with their state, the harnesses found that no
 * account has, and the local servers. Built from the one detector; a probe that does not answer in five seconds is `unknown`, a version
 * that cannot be read is left out.
 */
export function createProviders({ clock, machine, binaryFound }: { clock: Clock; machine: Machine; binaryFound: (command: string) => boolean }) {
  const limited: Machine = {
    resolveBinary: machine.resolveBinary,
    version: (command) => within(clock, machine.version(command).then((read) => read?.trim() || undefined, () => undefined), () => undefined),
    login: (harness, configDir, command) => within(clock, machine.login(harness, configDir, command), () => 'unknown'),
    localModels: (local) =>
      within(clock, machine.localModels(local), () => {
        throw new Error('the server did not answer in time');
      }),
  };

  return async (): Promise<ProvidersReply> => {
    const read = readProvidersFile();
    if (read.ok === false) {
      const { path, message } = read.errors[0]!;
      return { accounts: [], fileExists: true, unadded: [], servers: [], problem: { path, message, code: 'providers.keyInvalid', params: { path } } };
    }
    const providers: Providers = read.providers;
    const fileExists = existsSync(providersPathOf());
    const uses = whoUses();
    const detected = await detect(limited, providers);

    const accounts = await Promise.all(
      Object.entries(providers).map(async ([name, account]) => {
        const seen = detected.harnesses[account.harness];
        // an account with its own binary is judged by that one, not by the first on the PATH
        const found = account.command === undefined ? seen.found : binaryFound(account.command);
        const path = account.command ?? (seen.found ? seen.path : undefined);
        const version = account.command === undefined ? (seen.found ? seen.version : undefined) : found ? await limited.version(account.command) : undefined;
        const login = detected.accounts[name];
        const state: ToolState = found === false ? 'missing' : login === 'in' ? 'ready' : login === 'out' ? 'signedOut' : 'unknown';
        return {
          name,
          harness: account.harness,
          ...(account.displayName !== undefined && { displayName: account.displayName }),
          ...(account.label !== undefined && { label: account.label }),
          ...(account.icon !== undefined && { icon: account.icon }),
          ...(account.color !== undefined && { color: account.color }),
          ...(account.model !== undefined && { model: account.model }),
          ...(account.effort !== undefined && { effort: account.effort }),
          ...(account.command !== undefined && { command: account.command }),
          ...(account.configDir !== undefined && { configDir: account.configDir }),
          ...(account.model !== undefined && { model: account.model }),
          ...(account.provider !== undefined && { provider: account.provider }),
          ...(account.autoCompact !== undefined && { autoCompact: account.autoCompact }),
          ...(account.launchArgs !== undefined && { launchArgs: account.launchArgs }),
          ...(account.idleCompaction !== undefined && { idleCompaction: account.idleCompaction }),
          ...(uses !== undefined && { uses: uses.get(name) ?? [] }),
          found,
          ...(found && path !== undefined && { path }),
          ...(version !== undefined && { version }),
          state,
        };
      }),
    );
    const unadded = accountHarnessNames.flatMap((harness) => {
      const seen = detected.harnesses[harness];
      return seen.found && accounts.every((account) => account.harness !== harness) ? [{ harness, path: seen.path, ...(seen.version !== undefined && { version: seen.version }) }] : [];
    });
    const servers = localKinds.map((kind) => {
      const server = detected.servers[kind];
      return { kind, running: server.running, models: server.running ? server.models : [] };
    });
    return { accounts, fileExists, unadded, servers, ...(read.textGenerator && { textGenerator: read.textGenerator }) };
  };
}
