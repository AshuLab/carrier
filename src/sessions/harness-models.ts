import { spawn } from 'node:child_process';
import { tmpdir } from 'node:os';

/**
 * The models of a harness as a role names them ([ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md), [ADR 0084](../../docs/adr/server/0084-the-models-of-antigravity-that-a-role-names-come-from-the-host-even-now-that-the-chat-serves-antigravity.md), `harnessModels`): the full id with the level in it, which the Antigravity runner lists apart (a family and an option), so its own CLI is asked on the host,
 * with the binary and the environment the host runs that account with, and the app never runs it.
 */
export type HarnessModel = { id: string; label: string };
export type HarnessModelsReply = { harness: HarnessModelsHarness; models: HarnessModel[] };
/** The harnesses this request answers for; a chat lists its models through `agentOptions`. */
export const harnessModelsHarnesses = ['agy'] as const;
export type HarnessModelsHarness = (typeof harnessModelsHarnesses)[number];

export const MODELS_LIMIT_MS = 20_000;
const MAX_OUTPUT_BYTES = 256 * 1024;

/**
 * The models `agy models` prints: a first line "Fetching available models...", then `id<TAB>label` for each. A line with no tab, an empty id or label, or an id with a space is not a model.
 * (The app read it the same way before the host did: `parseAgyModels` of the Swift `ModelPicker.swift` and its fixtures.)
 */
export function parseAgyModels(output: string): HarnessModel[] {
  const models: HarnessModel[] = [];
  for (const line of output.split(/\r?\n/)) {
    const tab = line.indexOf('\t');
    if (tab < 0) continue;
    const id = line.slice(0, tab).trim();
    const label = line.slice(tab + 1).trim();
    if (id === '' || label === '' || id.includes(' ')) continue;
    models.push({ id, label });
  }
  return models;
}

/** Why the CLI gave no list: it could not start, exited with an error, printed too much, or did not finish in time. */
export class ModelsRunFailed extends Error {
  readonly reason: 'failed' | 'timeout';
  constructor(reason: 'failed' | 'timeout', message: string) {
    super(message);
    this.reason = reason;
  }
}

/**
 * Runs `command models` and answers what it printed. No shell, stdin closed, its own process group: a CLI that hangs is killed with whatever it started after `timeoutMs`, and the answer is
 * given then even when a child it left behind still holds the pipe. Throws `ModelsRunFailed`; never hangs.
 */
export function runModels(command: string, env: NodeJS.ProcessEnv, timeoutMs = MODELS_LIMIT_MS): Promise<string> {
  return new Promise((resolve, reject) => {
    let output = '';
    let bytes = 0;
    let done = false;
    const child = spawn(command, ['models'], { cwd: tmpdir(), env, stdio: ['ignore', 'pipe', 'ignore'], detached: true });
    const end = (settle: () => void) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      try {
        if (child.pid !== undefined) process.kill(-child.pid, 'SIGKILL');
      } catch {
        // the group is already gone
      }
      child.stdout.destroy();
      settle();
    };
    const timer = setTimeout(() => end(() => reject(new ModelsRunFailed('timeout', `the CLI did not answer in ${timeoutMs} ms`))), timeoutMs);
    child.stdout.setEncoding('utf8');
    child.stdout.on('data', (chunk: string) => {
      bytes += Buffer.byteLength(chunk);
      if (bytes > MAX_OUTPUT_BYTES) return end(() => reject(new ModelsRunFailed('failed', 'the CLI printed more than a list of models')));
      output += chunk;
    });
    child.on('error', (error) => end(() => reject(new ModelsRunFailed('failed', error.message))));
    child.on('close', (code) => end(() => (code === 0 ? resolve(output) : reject(new ModelsRunFailed('failed', `the CLI exited with ${code}`)))));
  });
}
