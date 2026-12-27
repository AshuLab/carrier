import { useState } from 'react';
import { Button } from '@/components/ui/button';
import * as copy from '../../core/copy/copy.generated.ts';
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
};

/** The keys of an action: pressed, it takes the next ones. Esc leaves it as it was and Delete takes them away. */
export function KeyRecorder({ label, combo, mac, read, problemOf, save, said }: Props) {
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
  return (
    <Button variant={isRecording ? 'secondary' : 'outline'} size="sm" className="min-w-24 font-normal" aria-label={copy.keybindingsShortcutFor(locale, { action: label })} aria-pressed={isRecording} onClick={start} onBlur={end} onKeyDown={press}>
      {isRecording ? copy.keybindingsPressKeys(locale) : combo ? comboWords(combo, mac) : <span className="text-muted-foreground">{copy.keybindingsNone(locale)}</span>}
    </Button>
  );
}
