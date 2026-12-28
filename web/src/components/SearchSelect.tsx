import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Combobox, ComboboxContent, ComboboxInput, ComboboxItem, ComboboxList, ComboboxTrigger } from '@/components/ui/combobox';
import * as copy from '../../../src/client/copy/copy.generated.ts';
import type { Choice } from './ChoiceSelect.tsx';

const locale = navigator.language;
const fold = (words: string) => words.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
/** A list with more than this is searched. */
export const LONG_LIST = 8;
type Props = {
  label: string;
  value?: string;
  choices: Choice<string>[];
  choose(value: string): void;
  /** What it says with nothing chosen. */
  empty?: string;
  disabled?: boolean;
  /** Takes what was typed when no choice is called so. */
  takesTyped?: boolean;
  /** With no lines around it, for a line of tools. */
  isQuiet?: boolean;
};

/** One of a long list, found by typing. A value that is not in it is shown as it is. */
export function SearchSelect({ label, value, choices, choose, empty, disabled, takesTyped, isQuiet }: Props) {
  const [typed, setTyped] = useState('');
  const name = typed.trim();
  const shown = choices.filter((one) => fold(`${one.words} ${one.value}`).includes(fold(name)));
  const isNew = takesTyped && name !== '' && choices.every((one) => one.value !== name);
  const words = choices.find((one) => one.value === (value ?? ''))?.words ?? (value || empty || label);
  const note = shown.length > 0 || isNew ? undefined : takesTyped && choices.every((one) => one.value === '') ? copy.chatPickerNoList(locale) : copy.chatComposerNoMatch(locale);
  return (
    <Combobox value={value ?? ''} inputValue={typed} onInputValueChange={setTyped} onValueChange={(next) => next !== null && choose(next)} onOpenChange={() => setTyped('')} filter={null} disabled={disabled}>
      <ComboboxTrigger render={<Button size="sm" variant="ghost" className={isQuiet ? 'max-w-48 font-normal' : '-mr-1.5 max-w-60 px-1.5 font-normal'} />} aria-label={`${label}: ${words}`} title={label}><span className="truncate">{words}</span></ComboboxTrigger>
      <ComboboxContent align={isQuiet ? 'start' : 'end'} className="w-72">
        <ComboboxInput showTrigger={false} aria-label={copy.chatPickerSearch(locale)} placeholder={copy.chatPickerSearch(locale)} />
        <ComboboxList>
          {shown.map((one) => <ComboboxItem key={one.value} value={one.value} disabled={one.disabled}>{one.mark}<span className="truncate">{one.words}</span></ComboboxItem>)}
          {isNew && <ComboboxItem value={name}><span className="flex min-w-0 flex-col"><span className="truncate">{copy.chatPickerUse(locale, { name })}</span><span className="text-xs text-muted-foreground">{copy.chatPickerUseDetail(locale)}</span></span></ComboboxItem>}
        </ComboboxList>
        {note && <p role="status" className="px-3 py-2 text-xs text-muted-foreground">{note}</p>}
      </ComboboxContent>
    </Combobox>
  );
}
