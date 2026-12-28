import type { AccountHarness } from '../harnesses/names.ts';
import { claudeLocalEnv, localKinds, localLabel, localUrl, type LocalProvider } from '../harnesses/local.ts';
import { ChatRefused, type ChatConversation, type ChatEvent, type ChatOption, type ChatOptionValue, type ChatRunner } from './runner.ts';

// The models of LM Studio and Ollama in a chat (ADR 0120): the agent is the same, and its model is asked to this machine's server.
// A local model's id is `<server>:<the server's id>`, so a session, a default and a plan name it like any other model and it is never taken for one of the cloud.

/** What a server says of its models: which it has, and the context a loaded one has. Both reject when it does not answer. */
export type LocalModels = { list: (server: LocalProvider) => Promise<string[]>; context: (server: LocalProvider, model: string) => Promise<number | undefined> };
type Open = Parameters<ChatRunner['open']>[0];

/** What points each agent at a server, for this one process: nothing is written in the agent's own files. */
const pointAt: Partial<Record<AccountHarness, (args: Open, server: LocalProvider, model: string) => Partial<Open>>> = {
  claude: ({ env }, server, model) => ({
    // its small tasks and its subagents name models of the cloud, which the server does not have; a cloud switched on in the environment would win over the address
    env: { ...env, ...claudeLocalEnv(server), ANTHROPIC_DEFAULT_HAIKU_MODEL: model, ANTHROPIC_DEFAULT_SONNET_MODEL: model, ANTHROPIC_DEFAULT_OPUS_MODEL: model, CLAUDE_CODE_SUBAGENT_MODEL: model, CLAUDE_CODE_USE_BEDROCK: '', CLAUDE_CODE_USE_VERTEX: '', CLAUDE_CODE_USE_FOUNDRY: '' },
  }),
  codex: ({ launch }, server) => ({ launch: { ...launch, launchArgs: [...(launch?.launchArgs ?? []), '-c', `model_provider="${server}"`] } }),
  opencode: ({ env, options }, server, model) => ({
    env: { ...env, OPENCODE_CONFIG_CONTENT: JSON.stringify({ small_model: `${server}/${model}`, provider: { [server]: { npm: '@ai-sdk/openai-compatible', name: localLabel[server], options: { baseURL: `${localUrl[server]}/v1` }, models: { [model]: { name: nameOf(model) } } } } }) },
    options: { ...options, model: `${server}/${model}` },
  }),
};

const nameOf = (model: string) => model.split('/').at(-1)!;
const idOf = (server: LocalProvider, model: string) => `${server}:${model}`;
const valueOf = (server: LocalProvider, model: string): ChatOptionValue => ({ id: idOf(server, model), label: nameOf(model), detail: localLabel[server], efforts: [], local: true });

/** The server and the model a model's id names; undefined for one that is not local. */
export function localModel(id: string | undefined): { server: LocalProvider; model: string } | undefined {
  const server = localKinds.find((kind) => id?.startsWith(`${kind}:`));
  return server === undefined ? undefined : { server, model: id!.slice(server.length + 1) };
}

/** What an agent offers, with the models of this machine after its own; an account that names a server has only that server's. */
export async function withLocalModels(options: ChatOption[], harness: AccountHarness, account: LocalProvider | undefined, servers: LocalModels): Promise<ChatOption[]> {
  if (pointAt[harness] === undefined) return options;
  const found = (await Promise.all((account === undefined ? localKinds : [account]).map(async (server) => (await servers.list(server).catch(() => [])).map((model) => valueOf(server, model))))).flat();
  return options.map((option) => (option.id === 'model' ? { ...option, values: [...(account === undefined ? option.values : []), ...found] } : option));
}

/** Runs an agent on a local model when its model is one, or when its account names a server. It never falls back to the cloud: a server that is off or a model that is gone refuses. */
export function withLocal(runner: ChatRunner, harness: AccountHarness, account: LocalProvider | undefined, servers: LocalModels): ChatRunner {
  return {
    async open(args) {
      const { model: asked, effort: _, ...rest } = args.options ?? {};
      const named = localModel(asked);
      const server = named?.server ?? account;
      if (server === undefined) return runner.open(args);
      const point = pointAt[harness];
      if (point === undefined) throw new ChatRefused('agent.noLocalModels', 'This agent cannot use a model of this machine');
      const models = await servers.list(server).catch(() => {
        throw new ChatRefused('agent.localServerDown', `${localLabel[server]} is not answering at ${localUrl[server]}; start it and try again`, { server: localLabel[server], url: localUrl[server] });
      });
      const wanted = named?.model ?? (asked === 'default' ? undefined : asked);
      const model = wanted ?? models[0];
      if (model === undefined || !models.includes(model)) throw new ChatRefused('agent.localModelGone', `${localLabel[server]} does not have the model "${model ?? ''}"`, { server: localLabel[server], model: model ?? '' });
      const local = { ...args, options: { ...rest, model } };
      return onLocal(await runner.open({ ...local, ...point(local, server, model) }), valueOf(server, model), () => servers.context(server, model));
    },
  };
}

/** A conversation on a local model keeps it: the agent's other models are of the cloud, and this process no longer reaches them. */
function onLocal(inner: ChatConversation, value: ChatOptionValue, context: () => Promise<number | undefined>): ChatConversation {
  let window: number | undefined;
  let asked = false;
  /** Asked once a turn when the model has begun to answer: before, the server may not have loaded it. */
  const ask = () => {
    if (asked) return;
    asked = true;
    void context().then((size) => (window = size ?? window), () => {});
  };
  const own: Partial<ChatConversation> = {
    get options() {
      return [...inner.options.filter((option) => option.id !== 'model' && option.id !== 'effort'), { id: 'model', label: 'Model', values: [value], current: value.id }];
    },
    async setOption(id, to) {
      if (id === 'model' && to === value.id) return;
      if (id === 'model') throw new ChatRefused('agent.option.valueUnknown', `"${to}" is not a value of ${id}`, { value: to, option: id });
      if (id === 'effort') throw new ChatRefused('agent.option.unknown', `There is no option "${id}"`, { option: id });
      return inner.setOption(id, to);
    },
    onEvent: (listener) => inner.onEvent((event) => {
      if (event.kind === 'option' && (event.id === 'model' || event.id === 'effort')) return;
      if (event.kind !== 'turn_end') {
        ask();
        return listener(event);
      }
      asked = false;
      listener(ended(event, value.id, window));
    }),
  };
  return new Proxy(inner, {
    get(target, key) {
      if (key in own) return Reflect.get(own, key);
      const found = Reflect.get(target, key, target);
      return typeof found === 'function' ? found.bind(target) : found;
    },
  });
}

/** An agent prices a model it does not know, and guesses the size of its context, as if it were one of the cloud: the price goes and the server says the size. Named by its whole id, so what was used is counted as local. */
function ended(event: Extract<ChatEvent, { kind: 'turn_end' }>, model: string, window: number | undefined): ChatEvent {
  const { total_cost_usd: _, context_window: __, contextWindow: ___, ...usage } = event.usage ?? {};
  return { ...event, model, ...(event.usage !== undefined && { usage: { ...usage, ...(window !== undefined && { contextWindow: window }) } }) };
}
