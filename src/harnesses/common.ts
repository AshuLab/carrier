import { accessSync, constants } from 'node:fs';
import { delimiter, join } from 'node:path';
import type { AgentTask } from '../execution/agent-runner.ts';
import type { ExecutionUsage } from '../storage/executions.ts';
import type { AgentEvent, EventState } from '../execution/events.ts';

/** What to spawn for one execution. The env is the full child environment. */
export interface AgentCommand {
  bin: string;
  args: string[];
  cwd: string;
  env: Record<string, string>;
}

/** What one output line of a harness CLI tells the runner. */
export interface LineSignal {
  session?: string;
  /** The text of the authentication error, as the tool printed it. */
  authFailed?: { detail: string };
  /** An API error the agent printed as its final result. */
  failure?: { kind: 'usage_limit' | 'api_error'; detail: string };
  sessionUnavailable?: true;
  /** What the line reports having used; the runner adds up those of the whole run. */
  usage?: ExecutionUsage;
}

/** The part of the runner that is specific to one harness CLI; each harness (Claude, Codex, Antigravity) provides one. */
export interface HarnessAdapter {
  command(task: AgentTask, ctx: CommandContext): AgentCommand;
  /** `stream` is where the line came from: text on stderr and a tool's own output on stdout do not mean the same. */
  parseLine(line: string, stream: 'stdout' | 'stderr'): LineSignal | undefined;
  /** Zero or more events for one stdout line. Never throws; a line it does not know gives []. Absent until the harness has a parser. */
  parseEvents?(line: string, state: EventState): AgentEvent[];
}

export interface CommandContext {
  binary: string;
  /** GitHub token of this execution only; it goes to the child env and nowhere else. */
  githubToken: string;
  /** Commit author for bots: Forge does not export it outside its interactive mode. */
  gitIdentity?: { name: string; email: string };
  /** Forge agent of a forge profile; git asks `agent-forge` for a fresh token with it. A name, not a secret. */
  forgeAgent?: string;
  /** Environment the child inherits. */
  baseEnv: NodeJS.ProcessEnv;
}

/** Marker in the child's argv, so a later process finds the executions an earlier one left running. */
export const markerFor = (executionId: string) => `carrier-exec-${executionId}`;

// git over HTTPS ignores GH_TOKEN: it asks the user's credential helpers (on macOS the keychain, i.e. the person's own login),
// so without this every push and branch operation of a bot would be made as that person. The first entry empties the helper
// list; the second answers with the execution's token, read from the environment when git asks (the token is not in the value).
// For a Forge bot (CARRIER_FORGE_AGENT set; read as a variable, never pasted into this text) it asks `agent-forge` for a token
// minted now, since the one the run started with expires after about an hour; if Forge prints nothing, fails or takes longer
// than 10 seconds (a watchdog kills it; `timeout` is not on a stock macOS, and CARRIER_FORGE_TIMEOUT is only for the tests), the starting token.
// Only `get` answers: git's `store` and `erase` must not mint tokens for nothing.
const gitUsesToken =
  '!f() { [ "$1" = get ] || return 0; echo username=x-access-token; t=; o=; ' +
  'trap \'[ -n "$o" ] && rm -f -- "$o"\' EXIT; ' +
  'if [ -n "$CARRIER_FORGE_AGENT" ] && o=$(mktemp); then ' +
  'agent-forge token --agent "$CARRIER_FORGE_AGENT" >"$o" 2>/dev/null & p=$!; ' +
  '(sleep "${CARRIER_FORGE_TIMEOUT:-10}"; kill $p) >/dev/null 2>&1 & w=$!; ' +
  '{ wait $p; kill $w; wait $w; } 2>/dev/null; t=$(cat "$o"); rm -f -- "$o"; o=; fi; ' +
  'echo "password=${t:-$GH_TOKEN}"; }; f';

export function childEnv({ githubToken, gitIdentity, forgeAgent, baseEnv }: CommandContext): Record<string, string> {
  const identity = gitIdentity && {
    GIT_AUTHOR_NAME: gitIdentity.name,
    GIT_AUTHOR_EMAIL: gitIdentity.email,
    GIT_COMMITTER_NAME: gitIdentity.name,
    GIT_COMMITTER_EMAIL: gitIdentity.email,
  };
  const inherited = Object.entries(baseEnv).filter((e): e is [string, string] => e[1] !== undefined);
  const env = Object.fromEntries(inherited);
  // Keeps the config entries the environment already had (GIT_CONFIG_COUNT) and adds ours after them.
  const first = Number.isInteger(Number(env.GIT_CONFIG_COUNT)) ? Number(env.GIT_CONFIG_COUNT) : 0;
  const credentialHelper = {
    GIT_CONFIG_COUNT: String(first + 2),
    [`GIT_CONFIG_KEY_${first}`]: 'credential.helper',
    [`GIT_CONFIG_VALUE_${first}`]: '',
    [`GIT_CONFIG_KEY_${first + 1}`]: 'credential.helper',
    [`GIT_CONFIG_VALUE_${first + 1}`]: gitUsesToken,
  };
  return { ...env, GH_TOKEN: githubToken, GITHUB_TOKEN: githubToken, ...credentialHelper, ...identity, ...(forgeAgent && { CARRIER_FORGE_AGENT: forgeAgent }) };
}

const isExecutable = (path: string) => {
  try {
    accessSync(path, constants.X_OK);
    return true;
  } catch {
    return false;
  }
};

/**
 * The real CLI binary, never a wrapper: Superset (now Paradev) puts wrappers under ~/.superset/bin or ~/.paradev/bin
 * ahead of the real one on PATH (they add flags and trap signals), see docs/research/headless-agents.md.
 */
export function resolveBinary(name: string, path = process.env.PATH ?? '', executable = isExecutable): string {
  for (const dir of path.split(delimiter)) {
    if (dir === '' || /\/\.(superset|paradev)\//.test(`${dir}/`)) continue;
    if (executable(join(dir, name))) return join(dir, name);
  }
  throw new Error(`cannot find the real "${name}" binary on PATH`);
}

let lastLine: string | undefined;
let lastParse: { value: unknown } | { error: unknown } = { value: undefined };

/**
 * `JSON.parse` of an output line, remembered for the next call with the same line: the runner gives each line to `parseEvents` and then to `parseLine`, and it is
 * parsed once, the second one getting the same value or the same error, and the line is forgotten with it. The adapters only read what this returns, so sharing it is safe.
 * ponytail: one entry for the whole process, which only works while the two calls for a line come one after the other; a line only one of them reads (stderr) stays until the next.
 */
export function parseJsonLine(line: string): unknown {
  const seen = line === lastLine;
  if (!seen) {
    lastLine = undefined; // a throw below must not leave the old line paired with the new answer
    try {
      lastParse = { value: JSON.parse(line) };
    } catch (error) {
      lastParse = { error };
    }
    lastLine = line;
  }
  const answer = lastParse;
  if (seen) {
    lastLine = undefined; // both readers have it: a line of ten megabytes is not kept after the run
    lastParse = { value: undefined };
  }
  if ('error' in answer) throw answer.error;
  return answer.value;
}

/**
 * The lines of a stream that arrives in chunks: `push` gives the complete lines a chunk finishes, and what is left of the last one waits in pieces, so a line of
 * ten megabytes is joined once when its newline comes and not searched again with every chunk. `rest` is what has no newline yet.
 */
export function splitLines() {
  let pieces: string[] = [];
  return {
    push(chunk: string): string[] {
      const last = chunk.lastIndexOf('\n');
      if (last === -1) {
        if (chunk !== '') pieces.push(chunk);
        return [];
      }
      const lines = (pieces.join('') + chunk.slice(0, last)).split('\n');
      const after = chunk.slice(last + 1);
      pieces = after === '' ? [] : [after];
      return lines;
    },
    rest(): string {
      const rest = pieces.join('');
      pieces = [];
      return rest;
    },
  };
}
