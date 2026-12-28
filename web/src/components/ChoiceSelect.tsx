import type { ReactNode } from 'react';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';

export type Choice<Value extends string | number> = { value: Value; words: string; disabled?: boolean; /** What it looks like, before its words. */ mark?: ReactNode };
type Props<Value extends string | number> = { id?: string; label: string; value: Value | undefined; choices: Choice<Value>[]; choose(value: Value): void; disabled?: boolean; /** What it says with nothing chosen. */ empty?: string; className?: string };

/** The select takes an empty value for nothing chosen, and here it can be a choice. */
const keyOf = (value: string | number) => (value === '' ? ' ' : String(value));
const wordsOf = <Value extends string | number>({ words, mark }: Choice<Value>) => (mark ? <span className="flex items-center gap-2">{mark}{words}</span> : words);

/** One of a list. A value that is not in it is shown as it is, so that what is saved is never hidden. */
export function ChoiceSelect<Value extends string | number>({ id, label, value: chosen, choices, choose, disabled, empty, className = 'max-w-60' }: Props<Value>) {
  const value = chosen ?? choices.find((one) => one.value === '')?.value; // nothing chosen is the choice that stands for it, when there is one
  const all = value === undefined || choices.some((one) => one.value === value) ? choices : [{ value, words: String(value) }, ...choices];
  return (
    <Select items={all.map((one) => ({ value: keyOf(one.value), label: wordsOf(one) }))} value={value === undefined ? null : keyOf(value)} disabled={disabled} onValueChange={(next) => {
      const picked = all.find((one) => keyOf(one.value) === next);
      if (picked) choose(picked.value);
    }}>
      <SelectTrigger id={id} size="sm" isPlain aria-label={label} className={className}><SelectValue placeholder={empty} /></SelectTrigger>
      <SelectContent align="end">{all.map((one) => <SelectItem key={keyOf(one.value)} value={keyOf(one.value)} disabled={one.disabled}>{wordsOf(one)}</SelectItem>)}</SelectContent>
    </Select>
  );
}
