import { Fragment } from 'react';
import type { Choice as Option } from '@/components/ChoiceSelect';
import { OpensMark } from '@/components/OpensMark';
import { Segmented } from '@/components/Segmented';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { Separator } from '@/components/ui/separator';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { Choice, Models } from '../message/agent-choices.tsx';
import { labelOf, shortOf } from '../message/option-words.ts';
import type { AgentModel } from '../useAgentOptions.ts';

const locale = navigator.language;
export type Chosen = { agent?: string; model?: string; effort?: string };
type Props = {
  label: string;
  value: Chosen;
  agents: Option<string>[];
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
const levelWords = (level: string) => labelOf('effort', { id: level, label: level });

/** Who does it, in one button: the agent, its model and how hard it thinks. A model is of its agent, and its level of the model. */
export function ModelChoice({ label, value: { agent, model, effort }, agents, models, efforts, noAgent, noModel, noEffort, disabled, choose }: Props) {
  const shown = agents.find(({ value }) => value === agent);
  const levels = models.find(({ id }) => id === model)?.efforts ?? efforts;
  const modelWords = agent && (models.find(({ id }) => id === model)?.label ?? model ?? noModel ?? copy.rolesChoose(locale));
  const words = agent ? [shown?.words ?? agent, modelWords!, effort && levelWords(effort)].filter((one) => one !== undefined && one !== '') : [noAgent ?? copy.rolesChoose(locale)];
  const all = [...(noAgent === undefined ? [] : [{ value: '', words: noAgent }]), ...(agent && shown === undefined ? [{ value: agent, words: agent }] : []), ...agents];
  return (
    <Popover>
      <PopoverTrigger disabled={disabled} render={<Button size="sm" variant="ghost" className="-mr-1.5 max-w-[calc(100%+0.375rem)] min-w-0 gap-1.5 px-1.5 text-sm font-normal" />} aria-label={`${label}: ${words.join(', ')}`}>
        {shown?.mark}<span className="truncate">{words.map((word, at) => <Fragment key={at}>{at > 0 && ' · '}<span className={at === words.length - 1 && at !== 2 || at === 1 ? undefined : 'text-muted-foreground'}>{word}</span></Fragment>)}</span>
        <OpensMark />
      </PopoverTrigger>
      <PopoverContent align="end" aria-label={label} className="w-[min(28rem,calc(100vw-2rem))] gap-0 p-0">
        <Tabs value={agent ?? ''} onValueChange={(next: string) => next !== (agent ?? '') && choose({ agent: next || undefined })} className="gap-0">
          <TabsList variant="line" className="w-full justify-start overflow-x-auto px-2 pt-1 group-data-horizontal/tabs:h-10">
            {all.map((one) => <TabsTrigger key={one.value} value={one.value} disabled={'disabled' in one && one.disabled} className="flex-none px-2 after:bottom-0!">{'mark' in one && one.mark}{one.words}</TabsTrigger>)}
          </TabsList>
          {agent && (
            <TabsContent value={agent}>
              <Separator />
              <Models takesTyped key={agent} models={noModel === undefined ? models : [{ id: '', label: noModel }, ...models]} current={model ?? ''} choose={(next) => next !== (model ?? '') && choose({ agent, model: next || undefined })} />
              {(levels.length > 0 || effort) && (
                <>
                  <Separator />
                  <Choice title={copy.chatComposerReasoning(locale)} note={effort ? undefined : noEffort}><Segmented isWide label={copy.providersDefaultEffort(locale)} value={effort ?? ''} choices={['', ...levels].map((level) => ({ value: level, words: shortOf('effort', { id: level, label: level }) }))} choose={(next) => choose({ agent, model, effort: next || undefined })} /></Choice>
                </>
              )}
            </TabsContent>
          )}
        </Tabs>
      </PopoverContent>
    </Popover>
  );
}
