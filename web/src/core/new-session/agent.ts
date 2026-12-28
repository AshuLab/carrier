import { chooseAll, type Chosen } from '../../../../src/client/message/agent-options.ts';
import { projectAt } from '../projects/workspace.ts';
import { found, type Draft, type NewSessionState } from './state.ts';

/** The agent of a new session and what it starts with. */
export function agentChoice({ host, catalog, state, set }: Draft) {
  const kept = new Map<string, NewSessionState['offered']>();
  let turn = 0; // changes with the agent: an answer about the one before is of no use
  /** What to choose of the agent once it says what it offers. */
  let wantedOptions: Chosen | undefined;
  let optionsRead = Promise.resolve();

  /** What a session starts with: the project's own agent and what goes with it, over what the host says for every session. */
  const usual = () => {
    const { settings, projects, info } = catalog.state();
    const { place } = state();
    const own = (place?.kind === 'folder' || place?.kind === 'repo') ? projectAt(projects, place.folder, info?.home ?? '')?.defaults : undefined;
    const { agent = '', model = '', effort = '', access = {} } = settings?.newSession ?? {};
    return { own, start: own?.agent === undefined ? { agent, model, effort, access } : { agent: own.agent, model: own.model ?? '', effort: own.effort ?? '', access: { ...access, ...own.access } } };
  };
  const chooseAgent = (agent: string, options?: Chosen) => {
    const asked = ++turn;
    const { start } = usual();
    const own = start.agent === agent ? Object.fromEntries(Object.entries({ model: start.model, effort: start.effort }).filter(([, value]) => value !== '')) : {};
    const wants = options ?? { ...start.access, ...own };
    const known = kept.get(agent);
    wantedOptions = known === undefined ? wants : undefined;
    set({ agent, offered: known ?? { options: [], commands: [] }, chosen: known === undefined ? {} : chooseAll(known.options, wants), loadingOptions: known === undefined, optionsProblem: undefined });
    optionsRead = (async () => {
      try {
        const offered = await host.ask('agentOptions', { agent }); // starts the agent on the host, so it can take a while
        kept.set(agent, offered);
        if (asked !== turn) return;
        const chosen = chooseAll(offered.options, wantedOptions ?? state().chosen);
        wantedOptions = undefined;
        set({ offered, chosen, loadingOptions: false });
      } catch (error) {
        if (asked === turn) set({ loadingOptions: false, ...(known === undefined && { optionsProblem: error as Error }) });
      }
    })();
  };
  /** An agent that can work: the one there is, else the host's own, else the first. */
  const check = () => {
    const now = catalog.state();
    if (now.offers === undefined || found(now, state().agent)) return;
    const next = [usual().start.agent, ...now.offers.agents.map((agent) => agent.name)].find((agent) => found(now, agent));
    if (next !== undefined) return chooseAgent(next);
    turn++;
    wantedOptions = undefined;
    set({ agent: undefined, offered: { options: [], commands: [] }, chosen: {}, loadingOptions: false, optionsProblem: undefined });
  };

  return {
    usual,
    choose: chooseAgent,
    check,
    /** What is chosen, or will be once the agent says what it offers. */
    options: () => wantedOptions ?? state().chosen,
    wanted: () => wantedOptions,
    /** Ends when the agent said what it offers, or could not. */
    read: () => optionsRead,
  };
}
export type AgentChoice = ReturnType<typeof agentChoice>;
