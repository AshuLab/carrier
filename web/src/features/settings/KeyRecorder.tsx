import { cn } from 'cn';
import { useState } from 'react';
import { XIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { comboWords } from '../../core/preferences/global-keys.ts';
import type { KeyPress } from '../../core/preferences/shortcuts.ts';

const locale = navigator.language;
type Props = {
  label: string;
  combo: string | undefined;
  mac: boolean;
  read(press: KeyPress): string | undefined;
  /** Why it cannot be given these keys. */
  problemOf(combo: string): string | undefined;
  /** Undefined clears it. */
  save(combo: string | undefined): void;
  said(problem: string | undefined): void;
  /** With a button to record and one to clear beside the keys, which then only say what they are. */
  hasButtons?: boolean;
};

/** The keys of an action: pressed, it takes the next ones. Esc leaves it as it was and Delete takes them away. */
export function KeyRecorder({ label, combo, mac, read, problemOf, save, said, hasButtons }: Props) {
  const [isRecording, setRecording] = useState(false);
  const end = () => setRecording(false);
  const press = (event: React.KeyboardEvent) => {
    if (isRecording === false) return;
    event.preventDefault();
    event.stopPropagation();
    if (event.key === 'Escape') return end();
    if (event.key === 'Backspace' || event.key === 'Delete') {
      save(undefined);
      said(undefined);
      return end();
    }
    const next = read(event);
    if (next === undefined) return;
    const problem = problemOf(next);
    said(problem);
    if (problem !== undefined) return;
    save(next);
    end();
  };
  const start = () => {
    said(undefined);
    setRecording(true);
  };
  const words = isRecording ? copy.keybindingsPressKeys(locale) : combo ? comboWords(combo, mac) : <span className="text-muted-foreground">{copy.keybindingsNone(locale)}</span>;
  const cap = cn('inline-flex h-7 min-w-24 items-center justify-center rounded-md! bg-foreground/8 px-2.5 font-mono text-xs font-semibold', isRecording && 'bg-foreground/12 text-primary ring-[1.5px] ring-primary');
  const listens = { onBlur: end, onKeyDown: press };
  if (hasButtons !== true) return <Button variant="secondary" size="sm" className={cap} aria-label={copy.keybindingsShortcutFor(locale, { action: label })} aria-pressed={isRecording} onClick={start} {...listens}>{words}</Button>;
  return (
    <>
      <span className={cap}>{words}</span>
      <Button variant="secondary" size="sm" aria-label={isRecording ? undefined : copy.keybindingsShortcutFor(locale, { action: label })} onClick={isRecording ? end : start} {...listens}>{isRecording ? copy.dictationShortcutCancel(locale) : copy.dictationShortcutRecord(locale)}</Button>
      {combo && isRecording === false && <Button variant="secondary" size="sm" aria-label={copy.dictationShortcutClearThe(locale, { name: label })} onClick={() => {
        save(undefined);
        said(undefined);
      }}><XIcon />{copy.dictationShortcutClear(locale)}</Button>}
    </>
  );
}
