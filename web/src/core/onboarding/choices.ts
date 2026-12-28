import type { Ask } from '../../../../src/client/connection/service.ts';
import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { store } from '../../../../src/client/base/store.ts';
import { startAccount, type Agents } from './agents.ts';

type NewSession = SessionsReplies['getSessionsSettings']['settings']['newSession'];
export type ChoicesState = {
  /** The agent chosen, by its harness; absent until the person or the host's settings say one. */
  agent?: string;
  /** How much it can do (`permissionMode`); absent until the person or the host's settings say one. */
  access?: string;
  saved?: NewSession;
  isSaving?: boolean;
  problem?: Error;
};

/** The agent that shows as chosen: the person's, else the one the host has, else the first that is ready. */
export function agentShown({ agent, saved }: ChoicesState, { ready }: Agents): string | undefined {
  if (ready.some(({ harness }) => harness === agent)) return agent;
  return (ready.find(({ accounts }) => accounts.some(({ name }) => name === saved?.agent)) ?? ready[0])?.harness;
}
/** `auto` is only for a host that already has it. */
export const accessesOf = ({ saved }: ChoicesState) => ['free', 'acceptEdits', 'default', 'plan', ...(saved?.access.permissionMode === 'auto' ? ['auto'] : [])];

/** What the person chooses in the first run for new sessions. It lives in the host's settings, as Settings › Sessions writes them; `written` hears of each change. */
export function choicesStore({ ask, written }: { ask: Ask; written(): void }) {
  const { state, set, subscribe } = store<ChoicesState>({});
  const read = async () => (await ask('getSessionsSettings', {})).settings.newSession;
  /** Writes over what the host has now, since the whole of it is replaced; the host refuses an empty value, which is one that is left out. */
  const change = async (edit: (now: NewSession) => NewSession) => {
    const now = await read();
    const newSession = edit(now);
    const { agent, model, effort, access, workIn } = newSession;
    if (newSession !== now) await ask('editSessionsSettings', { changes: { newSession: { ...(agent && { agent }), ...(model && { model }), ...(effort && { effort }), ...(Object.keys(access).length > 0 && { access }), workIn } } });
    set({ saved: newSession });
    written();
  };
  /** Whether the flow can go on. A save that fails says why and stays; asked again it tries again and goes on whatever happens, since Settings has the same choice. */
  const save = async (work: () => Promise<void>) => {
    if (state().isSaving) return false;
    const isAgain = state().problem !== undefined;
    set({ isSaving: true, problem: undefined });
    try {
      await work();
      return true;
    } catch (error) {
      console.error('onboarding: saving the choice for new sessions failed', error);
      if (isAgain === false) set({ problem: error as Error });
      return isAgain;
    } finally {
      set({ isSaving: false });
    }
  };
  return {
    state,
    subscribe,
    choose: (choice: Pick<ChoicesState, 'agent' | 'access'>) => set(choice),
    /** What the host already has shows as chosen; it never moves a choice of the person. */
    load: async () => {
      const saved = await read().catch(() => undefined); // saving says what is wrong
      set({ saved, access: state().access ?? saved?.access.permissionMode });
    },
    /** Adds the agents that no account has yet, so all of them can be picked in a session, and makes the chosen one the agent of new sessions. */
    saveAgent: async (agents: Agents) => {
      const harness = agentShown(state(), agents);
      const agent = agents.ready.find((one) => one.harness === harness);
      if (agent === undefined) return true;
      return save(async () => {
        const unadded = agents.ready.filter(({ accounts }) => accounts.length === 0);
        if (unadded.length > 0) await ask('setAccounts', { accounts: unadded.map((one) => ({ name: one.harness, harness: one.harness })) });
        const { agents: chat } = await ask('offers', {}).catch(() => ({ agents: [] as SessionsReplies['offers']['agents'] }));
        const account = startAccount(agent);
        await change((now) => {
          const current = chat.find(({ name }) => name === now.agent)?.account ?? now.agent;
          if (agent.accounts.some(({ name }) => name === current)) return now; // another account of the same agent is a choice made in Settings
          return { ...now, agent: chat.find((one) => (one.account ?? one.name) === account)?.name ?? account, model: '', effort: '' }; // they were the other agent's
        });
      });
    },
    saveAccess: async () => {
      const { access } = state();
      return access !== undefined && save(() => change((now) => (now.access.permissionMode === access ? now : { ...now, access: { ...now.access, permissionMode: access } })));
    },
  };
}
export type Choices = ReturnType<typeof choicesStore>;
