import { ChoiceSelect, type Choice } from '@/components/ChoiceSelect';
import { SearchSelect } from '@/components/SearchSelect';
import * as copy from '../../core/copy/copy.generated.ts';
import type { AgentModel } from '../useAgentOptions.ts';

const locale = navigator.language;
export type Chosen = { agent?: string; model?: string; effort?: string };
type Props = {
  label: string;
  value: Chosen;
  agents: Choice<string>[];
  models: AgentModel[];
  /** The levels of a model that names none of its own. */
  efforts: string[];
  /** The words of "not one of them"; with none, it cannot be left empty. */
  noAgent?: string;
  noModel?: string;
  noEffort: string;
  disabled?: boolean;
  choose(next: Chosen): void;
};

/** Who does it: the agent, its model and how hard it thinks. A model is of its agent, and its level of the model. */
export function ModelChoice({ label, value: { agent, model, effort }, agents, models, efforts, noAgent, noModel, noEffort, disabled, choose }: Props) {
  const withNone = (words: string | undefined, choices: Choice<string>[]) => (words === undefined ? choices : [{ value: '', words }, ...choices]);
  const none = (words: string | undefined) => (words === undefined ? undefined : ''); // nothing chosen, where that is a choice
  const levels = models.find(({ id }) => id === model)?.efforts ?? efforts;
  return (
    <>
      <ChoiceSelect label={label} disabled={disabled} value={agent ?? none(noAgent)} empty={noAgent ?? copy.rolesChoose(locale)} choices={withNone(noAgent, agents)} choose={(next) => next !== agent && choose({ agent: next || undefined })} />
      {agent && <SearchSelect takesTyped label={copy.rolesModel(locale)} disabled={disabled} value={model} empty={noModel ?? copy.rolesChoose(locale)} choices={withNone(noModel, models.map(({ id, label: words }) => ({ value: id, words })))} choose={(next) => next !== model && choose({ agent, model: next || undefined })} />}
      {agent && (levels.length > 0 || effort) && <ChoiceSelect label={copy.providersDefaultEffort(locale)} disabled={disabled} value={effort ?? ''} choices={withNone(noEffort, levels.map((level) => ({ value: level, words: level })))} choose={(next) => choose({ agent, model, effort: next || undefined })} />}
    </>
  );
}
