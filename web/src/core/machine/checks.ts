import type { AskMachine } from '../../connection/machine.ts';
import type { MachineReplies, SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { oneAtATime, store } from '../../../../src/client/base/store.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';

// What this machine has for a session: the agents, as the service says them (`core/onboarding/agents.ts` reads them), `git` and, for the pull requests, `gh`. The same as the first run of the Mac app (docs/macos/onboarding.md).

export type ToolName = 'git' | 'gh';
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

const installOnMac = { git: 'xcode-select --install', gh: 'brew install gh && gh auth login' };

function programRow(tool: ToolName, programs: Programs | 'noAnswer' | undefined): ToolRow {
  if (programs === undefined) return { tool, state: 'checking' };
  if (programs === 'noAnswer') return { tool, state: 'noAnswer' };
  const program = programs[tool];
  if (program.found === false) return { tool, state: 'missing' };
  return { tool, state: program.signedIn === false ? 'signedOut' : 'ready', path: program.path, version: program.version, signedIn: program.signedIn };
}
export function toolRows({ programs }: Pick<ChecksState, 'programs'>): ToolRow[] {
  const isMac = programs !== undefined && programs !== 'noAnswer' && programs.system === 'darwin';
  const commandOf = ({ tool, state }: ToolRow) => (state === 'signedOut' ? 'gh auth login' : state === 'missing' && isMac ? installOnMac[tool] : undefined);
  return [programRow('git', programs), programRow('gh', programs)].map((row) => ({ ...row, command: commandOf(row) }));
}
/** What the server runs with, in one line. No words before the machine said something. */
export function programsSummary(checks: ChecksState): { words: string; needsAttention: boolean } {
  const { programs } = checks;
  if (programs === undefined || programs === 'noAnswer') return { words: '', needsAttention: false };
  const git = toolRows(checks).find(({ tool }) => tool === 'git');
  const parts = [`carrier ${programs.carrier.version}`, programs.node && `Node.js ${programs.node.version.replace('v', '')}`, git?.version ? `git ${git.version}` : 'git', 'gh'];
  return { words: parts.filter(Boolean).join(' · '), needsAttention: git?.state === 'missing' };
}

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
