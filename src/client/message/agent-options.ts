import type { ChatOption } from '../connection/protocol.ts';

// What an agent lists before a session exists (its model, its reasoning, its access) with what the person chose over it.

export type Chosen = Record<string, string>;

/** The options as they stand with what was chosen: the reasoning levels are the chosen model's own, and a model with none has no such option. */
export function shownOptions(offered: ChatOption[], chosen: Chosen): ChatOption[] {
  const models = offered.find((option) => option.id === 'model');
  const model = models?.values.find((value) => value.id === chosen.model);
  return offered.flatMap((option) => {
    const current = chosen[option.id] ?? option.current;
    if (option.id !== 'effort' || model?.efforts === undefined) return [{ ...option, current }];
    if (model.efforts.length === 0) return [];
    const usual = model.id === models?.current ? option.current : (model.defaultEffort ?? option.current);
    return [{ ...option, values: model.efforts.map((id) => ({ id, label: id })), current: chosen.effort ?? usual }];
  });
}

/** `chosen` with one more choice; one that is not listed changes nothing, and a reasoning level that the new model lacks is dropped. */
export function choose(offered: ChatOption[], chosen: Chosen, option: string, value: string): Chosen {
  const lists = (all: Chosen, id: string, wanted: string) => shownOptions(offered, all).some((shown) => shown.id === id && shown.values.some((one) => one.id === wanted));
  if (lists(chosen, option, value) === false) return chosen;
  const { effort, ...next } = { ...chosen, [option]: value };
  return effort !== undefined && lists(next, 'effort', effort) ? { ...next, effort } : next;
}

/** The ones of `wanted` that the agent lists, the model first since the levels depend on it. An access it does not list becomes asking: with none the session would start free. */
export function chooseAll(offered: ChatOption[], { model, ...others }: Chosen): Chosen {
  const wanted = [...(model === undefined ? [] : [['model', model] as const]), ...Object.entries(others)];
  const chosen = wanted.reduce<Chosen>((all, [option, value]) => choose(offered, all, option, value), {});
  const isAccessLost = chosen.permissionMode === undefined && Object.entries(others).some(([option, value]) => option !== 'effort' && value !== '' && chosen[option] !== value);
  return isAccessLost ? choose(offered, chosen, 'permissionMode', 'default') : chosen;
}
