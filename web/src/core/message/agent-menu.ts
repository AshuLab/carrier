import type { ChatOption } from '../../../../src/client/connection/protocol.ts';

// What the menu of a message box shows of the options of its agent.

type Value = ChatOption['values'][number];
/** The option about what the agent may do, its values from the most careful to the freest. One that is not here goes last. `dontAsk` is only of a child that reads. */
const carefulFirst: Record<string, string[]> = { permissionMode: ['dontAsk', 'plan', 'default', 'acceptEdits', 'auto', 'free'] };
const usual: Record<string, string> = { permissionMode: 'default' };
const isAccess = (id: string) => Object.hasOwn(carefulFirst, id);
export const currentOf = ({ values, current }: ChatOption): Value | undefined => values.find(({ id }) => id === current);

/** Whether the model that is chosen runs on the session's machine: it has a context and no limits. */
export const runsOnLocalModel = (options: ChatOption[]) => options.some((option) => option.id === 'model' && currentOf(option)?.local === true);

export type AgentMenu = {
  model?: ChatOption;
  reasoning?: ChatOption;
  access: ChatOption[];
  /** The rest of what the agent lists, in its order. */
  others: ChatOption[];
  /** The first access that is freer than what an agent usually starts with: the button says it. */
  freer?: { option: string; value: Value };
};
export function agentMenu(options: ChatOption[]): AgentMenu {
  const listed = (id: string) => options.find((option) => option.id === id && option.values.length > 0);
  const access = options.filter(({ id }) => isAccess(id)).map((option) => {
    const order = carefulFirst[option.id]!;
    const rank = ({ id }: Value) => (order.includes(id) ? order.indexOf(id) : order.length);
    return { ...option, values: option.values.toSorted((one, other) => rank(one) - rank(other)) };
  });
  const [freer] = access.flatMap(({ id, values, current }) => {
    const at = values.findIndex((one) => one.id === current);
    const start = values.findIndex((one) => one.id === usual[id]);
    return start >= 0 && at > start ? [{ option: id, value: values[at]! }] : [];
  });
  return { model: listed('model'), reasoning: listed('effort'), access, others: options.filter(({ id }) => id !== 'model' && id !== 'effort' && isAccess(id) === false), ...(freer && { freer }) };
}

export type Risk = 'low' | 'medium' | 'high';
/** How free a value is by its place among the ones of its option. */
export function riskOf(at: number, count: number): Risk {
  const share = at / Math.max(count - 1, 2);
  return share < 0.34 ? 'low' : share < 0.67 ? 'medium' : 'high';
}
