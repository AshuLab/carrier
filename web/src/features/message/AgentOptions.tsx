import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { LONG_LIST, SearchSelect } from '@/components/SearchSelect';
import type { ChatOption } from '../../connection/protocol.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { CatalogState } from '../../core/host/catalog.ts';
import { detailOf, labelOf } from './option-words.ts';

const locale = navigator.language;
type Props = { offers: CatalogState['offers']; agent?: string; chooseAgent(name: string): void; options: ChatOption[]; chooseOption(id: string, value: string): void; /** Why there are no options. */ note?: string };

/** Who gets the message: its agent, and the model, reasoning and access that agent offers. */
export function AgentOptions({ offers, agent, chooseAgent, options, chooseOption, note }: Props) {
  const agents = (offers?.agents ?? []).map(({ name, found }) => ({ id: name, label: name, disabled: found === false }));
  return (
    <>
      <Pick label={copy.chatPeekAgent(locale)} value={agent} values={agents} choose={chooseAgent} />
      {options.map((option) => <OptionPick key={option.id} option={option} choose={(value) => chooseOption(option.id, value)} />)}
      {note && <span role="status" className="text-xs font-normal">{note}</span>}
    </>
  );
}

/** One option of an agent, with what each of its values does. */
export const OptionPick = ({ option: { id, label, current, values }, choose }: { option: ChatOption; choose(value: string): void }) => <Pick label={label} value={current} values={values.map((one) => ({ id: one.id, label: labelOf(id, one), detail: detailOf(id, one.id) }))} choose={choose} />;

function Pick({ label, value, values, choose }: { label: string; value?: string; values: { id: string; label: string; detail?: string; disabled?: boolean }[]; choose(value: string): void }) {
  if (values.length === 0) return null;
  if (values.length > LONG_LIST) return <SearchSelect isQuiet label={label} value={value} choices={values.map((one) => ({ value: one.id, words: one.label, disabled: one.disabled }))} choose={choose} />;
  return (
    <Select items={Object.fromEntries(values.map((one) => [one.id, one.label]))} value={value ?? null} onValueChange={(next) => next !== null && choose(next)}>
      <SelectTrigger size="sm" aria-label={label} title={label} className="max-w-48 border-0 bg-transparent shadow-none hover:bg-muted dark:bg-transparent"><SelectValue placeholder={label} /></SelectTrigger>
      <SelectContent className={values.some(({ detail }) => detail) ? 'w-72' : undefined}>{values.map((one) => <SelectItem key={one.id} value={one.id} disabled={one.disabled}>{one.detail ? <span className="flex min-w-0 flex-col whitespace-normal"><span>{one.label}</span><span className="text-xs text-muted-foreground">{one.detail}</span></span> : one.label}</SelectItem>)}</SelectContent>
    </Select>
  );
}
