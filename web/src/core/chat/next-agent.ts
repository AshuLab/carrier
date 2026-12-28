import { choose, chooseAll, shownOptions, type Chosen } from '../../../../src/client/message/agent-options.ts';
import type { Box } from './box-state.ts';

/** Who gets the next message and with what options, while its agent does not run. */
export function nextAgent({ host, conversation, sessionId, memory, state, set }: Box) {
  // the host does not say what a session that sleeps runs with, so it is the last that was seen
  const memoryKey = `carrier.options.${sessionId}`;
  let remembered = JSON.parse(memory.getItem(memoryKey) ?? '{}') as Chosen;
  let seen: unknown;
  let asked: string | undefined;

  const readOffer = async (agent: string) => {
    if (asked === agent) return;
    asked = agent;
    try {
      const offered = await host.ask('agentOptions', { agent });
      if (asked === agent) set({ offered, chosen: chooseAll(offered.options, state().chosen) });
    } catch (error) {
      if (asked !== agent) return;
      asked = undefined;
      set({ optionProblem: error as Error });
    }
  };
  /** Keeps what the agent runs with, and asks what one that sleeps offers. */
  const follow = () => {
    const { options, session } = conversation.state();
    if (options.length > 0 && options !== seen) {
      seen = options;
      remembered = Object.fromEntries(options.map(({ id, current }) => [id, current]));
      memory.setItem(memoryKey, JSON.stringify(remembered));
    }
    if (session?.live === false && session.archived === false && session.preparation === null && state().agent === undefined && host.state().status === 'connected') void readOffer(session.agent);
  };

  return {
    follow,
    forget: () => memory.removeItem(memoryKey),
    commands: () => {
      const own = conversation.state().commands;
      return own.length > 0 && state().agent === undefined ? own : (state().offered?.commands ?? []);
    },
    /** The options as the next message finds them. */
    options: () => {
      const { offered, chosen, agent } = state();
      const own = conversation.state().options;
      return own.length > 0 && agent === undefined ? own : shownOptions(offered?.options ?? [], agent === undefined ? { ...remembered, ...chosen } : chosen);
    },
    /** Sets an option of the agent that runs; one of an agent that does not goes with the next message. */
    chooseOption: async (option: string, value: string) => {
      const { agent, offered, chosen } = state();
      if (agent === undefined && conversation.state().options.length > 0) return conversation.setOption(option, value);
      const own = agent === undefined ? remembered : {};
      const all = choose(offered?.options ?? [], { ...own, ...chosen }, option, value);
      set({ chosen: Object.fromEntries(Object.entries(all).filter(([id, picked]) => own[id] !== picked)) });
    },
    /** Picks who gets the next message; the session's own agent undoes it. */
    choose: (agent: string) => {
      asked = undefined;
      set({ agent: agent === conversation.state().session?.agent ? undefined : agent, offered: undefined, chosen: {}, optionProblem: undefined });
      if (state().agent === undefined) follow();
      else void readOffer(agent);
    },
    /** Makes the choice so, before the message goes. */
    apply: async () => {
      const { agent, chosen } = state();
      const options = Object.entries(chosen).sort(([a], [b]) => Number(b === 'model') - Number(a === 'model')); // the levels depend on the model
      if (agent !== undefined) await conversation.switchAgent(agent);
      else if (options.length > 0) await conversation.resume();
      else return;
      set({ agent: undefined, chosen: {} });
      for (const [option, value] of options) {
        try {
          await conversation.setOption(option, value);
        } catch (error) {
          set({ optionProblem: error as Error });
        }
      }
    },
  };
}
