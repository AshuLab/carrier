import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { LONG_LIST, SearchSelect } from '@/components/SearchSelect';
import type { ChatOption } from '../../connection/protocol.ts';
import { detailOf, labelOf } from './option-words.ts';

/** One option of an agent in a line of tools, with what each of its values does. */
export function OptionPick({ option: { id, label, current, values }, choose }: { option: ChatOption; choose(value: string): void }) {
  if (values.length === 0) return null;
  if (values.length > LONG_LIST) return <SearchSelect isQuiet label={label} value={current} choices={values.map((one) => ({ value: one.id, words: labelOf(id, one) }))} choose={choose} />;
  const all = values.map((one) => ({ id: one.id, words: labelOf(id, one), detail: detailOf(id, one) }));
  return (
    <Select items={Object.fromEntries(all.map((one) => [one.id, one.words]))} value={current} onValueChange={(next) => next !== null && choose(next)}>
      <SelectTrigger size="sm" aria-label={label} title={label} className="max-w-48 border-0 bg-transparent shadow-none hover:bg-muted dark:bg-transparent"><SelectValue placeholder={label} /></SelectTrigger>
      <SelectContent className={all.some(({ detail }) => detail) ? 'w-72' : undefined}>{all.map((one) => <SelectItem key={one.id} value={one.id}>{one.detail ? <span className="flex min-w-0 flex-col whitespace-normal"><span>{one.words}</span><span className="text-xs text-muted-foreground">{one.detail}</span></span> : one.words}</SelectItem>)}</SelectContent>
    </Select>
  );
}
