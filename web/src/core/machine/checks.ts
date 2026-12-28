import type { AskMachine } from '../../connection/machine.ts';
import type { MachineReplies, SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { oneAtATime, store } from '../../../../src/client/base/store.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';

// What this machine needs for a session to start: the agents, `git` and, for the pull requests, `gh`. The same as the first run of the Mac app (docs/macos/onboarding.md).

export type ToolName = 'claude' | 'codex' | 'agy' | 'git' | 'gh';
/** `noAnswer` is the service's silence, which is not "not installed". */
export type ToolRow = {
  tool: ToolName;
  state: 'checking' | 'ready' | 'signedOut' | 'missing' | 'noAnswer';
  path?: string;
  version?: string;
  signedIn?: boolean;
  /** What the person can type to put it right. Fixed lines: nothing a check found is ever a part of one. */
  command?: string;
};

type Providers = SessionsReplies['providers'];
type Programs = MachineReplies['programs'];

const agents = ['claude', 'codex', 'agy'] as const;
const signIn: Partial<Record<ToolName, string>> = { claude: 'claude auth login', codex: 'codex login', gh: 'gh auth login' };
const install: Partial<Record<ToolName, string>> = { claude: 'curl -fsSL https://claude.ai/install.sh | bash', codex: 'npm install -g @openai/codex' };
const installOnMac: Partial<Record<ToolName, string>> = { git: 'xcode-select --install', gh: 'brew install gh && gh auth login' };

function agentRow(tool: (typeof agents)[number], providers: Providers | 'noAnswer' | undefined): ToolRow {
  if (providers === undefined) return { tool, state: 'checking' };
  if (providers === 'noAnswer' || providers.problem !== undefined) return { tool, state: 'noAnswer' };
  const accounts = providers.accounts.filter(({ harness, found }) => harness === tool && found);
  const one = accounts.find(({ state }) => state === 'ready') ?? accounts.find(({ state }) => state === 'signedOut') ?? accounts[0] ?? providers.unadded.find(({ harness }) => harness === tool);
  if (one === undefined) return { tool, state: 'missing' };
  const state = 'state' in one ? one.state : 'unknown';
  // one whose sign-in nobody could read is not in the way of starting a session
  return { tool, state: state === 'signedOut' ? 'signedOut' : 'ready', path: one.path, version: one.version, ...(state === 'ready' && { signedIn: true }) };
}
function programRow(tool: 'git' | 'gh', programs: Programs | 'noAnswer' | undefined): ToolRow {
  if (programs === undefined) return { tool, state: 'checking' };
  if (programs === 'noAnswer') return { tool, state: 'noAnswer' };
  const program = programs[tool];
  if (program.found === false) return { tool, state: 'missing' };
  return { tool, state: program.signedIn === false ? 'signedOut' : 'ready', path: program.path, version: program.version, signedIn: program.signedIn };
}
export function toolRows({ providers, programs }: ChecksState): ToolRow[] {
  const system = programs === undefined || programs === 'noAnswer' ? undefined : programs.system;
  const commandOf = ({ tool, state }: ToolRow) => (state === 'signedOut' ? signIn[tool] : state === 'missing' ? (install[tool] ?? (system === 'darwin' ? installOnMac[tool] : undefined)) : undefined);
  return [...agents.map((tool) => agentRow(tool, providers)), programRow('git', programs), programRow('gh', programs)].map((row) => ({ ...row, command: commandOf(row) }));
}
/** What the server runs with, in one line. No words before the machine said something. */
export function programsSummary(checks: ChecksState): { words: string; needsAttention: boolean } {
  const { programs } = checks;
  if (programs === undefined || programs === 'noAnswer') return { words: '', needsAttention: false };
  const git = toolRows(checks).find(({ tool }) => tool === 'git');
  const parts = [`carrier ${programs.carrier.version}`, programs.node && `Node.js ${programs.node.version.replace('v', '')}`, git?.version ? `git ${git.version}` : 'git', 'gh'];
  return { words: parts.filter(Boolean).join(' · '), needsAttention: git?.state === 'missing' };
}
/** A session needs `git` and one agent. */
export const canStartSession = (rows: ToolRow[]) => rows.some(({ tool, state }) => tool === 'git' && state === 'ready') && rows.some(({ tool, state }) => tool !== 'git' && tool !== 'gh' && state === 'ready');

export type ChecksState = { providers?: Providers | 'noAnswer'; programs?: Programs | 'noAnswer' };

/** Looks at the machine when it is asked to: when the screen opens, on Check again and when the page is looked at again. What was found stays until the new answer. */
export function checksStore(ask: AskMachine, host: HostConnection) {
  const { state, set, subscribe } = store<ChecksState>({});
  const answered = <Answer>(answer: Promise<Answer>) => answer.catch(() => 'noAnswer' as const);
  const look = oneAtATime(async () => {
    await Promise.all([answered(ask('programs', {})).then((programs) => set({ programs })), answered(host.ask('providers', {})).then((providers) => set({ providers }))]);
  });
  let unfollow: (() => void) | undefined;
  return {
    state,
    subscribe,
    look,
    start: () => {
      if (unfollow !== undefined) return;
      unfollow = host.follow('offers', look); // the accounts, once the host answers and each time they change
      void look();
    },
    stop: () => {
      unfollow?.();
      unfollow = undefined;
    },
  };
}
export type Checks = ReturnType<typeof checksStore>;
