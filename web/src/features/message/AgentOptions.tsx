import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import type { ChatOption } from '../../connection/protocol.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { CatalogState } from '../../core/host/catalog.ts';

const locale = navigator.language;
type Props = { offers: CatalogState['offers']; agent?: string; chooseAgent(name: string): void; options: ChatOption[]; chooseOption(id: string, value: string): void };

/** Who gets the message: its agent, and the model, reasoning and access that agent offers. */
export function AgentOptions({ offers, agent, chooseAgent, options, chooseOption }: Props) {
  const agents = (offers?.agents ?? []).map(({ name, found }) => ({ id: name, label: name, disabled: found === false }));
  return (
    <>
      <Pick label={copy.chatPeekAgent(locale)} value={agent} values={agents} choose={chooseAgent} />
      {options.map(({ id, label, current, values }) => <Pick key={id} label={label} value={current} values={values} choose={(value) => chooseOption(id, value)} />)}
    </>
  );
}

function Pick({ label, value, values, choose }: { label: string; value?: string; values: { id: string; label: string; disabled?: boolean }[]; choose(value: string): void }) {
  if (values.length === 0) return null;
  return (
    <Select items={Object.fromEntries(values.map((one) => [one.id, one.label]))} value={value ?? null} onValueChange={(next) => next !== null && choose(next)}>
      <SelectTrigger size="sm" aria-label={label} title={label} className="max-w-48 border-0 bg-transparent shadow-none hover:bg-muted dark:bg-transparent"><SelectValue placeholder={label} /></SelectTrigger>
      <SelectContent>{values.map((one) => <SelectItem key={one.id} value={one.id} disabled={one.disabled}>{one.label}</SelectItem>)}</SelectContent>
    </Select>
  );
}
