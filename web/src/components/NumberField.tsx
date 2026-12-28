import { useEffect, useState } from 'react';
import { MinusIcon, PlusIcon } from '@/components/icons';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';
import * as copy from '../core/copy/copy.generated.ts';

const locale = navigator.language;
type Props = { label: string; value: number; /** Takes what is typed as it is, that may be no number: who saves it says why not. */ save(typed: string): void; least?: number; most?: number; /** What a click adds or takes. */ by?: number; isDecimal?: boolean; disabled?: boolean; /** After it. */ unit?: string };

/** A number, typed or one step at a time. It is saved when it is left, with Return, or at each step. */
export function NumberField({ label, value, save, least = -Infinity, most = Infinity, by = 1, isDecimal, disabled, unit }: Props) {
  const [text, setText] = useState(String(value));
  useEffect(() => setText(String(value)), [value]);
  const leave = () => void (text !== String(value) && save(text));
  const typed = Number(text.replace(',', '.'));
  const from = text.trim() === '' || Number.isNaN(typed) ? value : typed;
  const step = (way: 1 | -1) => {
    const next = String(Number(Math.min(Math.max(from + way * by, least), most).toFixed(4)));
    setText(next);
    save(next);
  };
  return (
    <span className="flex items-center gap-1.5">
      <InputGroup className="h-7 w-auto border-transparent bg-foreground/7 dark:bg-foreground/7">
        <InputGroupAddon><InputGroupButton size="icon-xs" aria-label={copy.pieceNumberLess(locale)} disabled={disabled || from <= least} onClick={() => step(-1)}><MinusIcon /></InputGroupButton></InputGroupAddon>
        <InputGroupInput aria-label={label} inputMode={isDecimal ? 'decimal' : 'numeric'} disabled={disabled} className="h-6 flex-none px-0! text-center tabular-nums" style={{ width: `${Math.max(3, text.length + 1)}ch` }} value={text} onChange={({ target }) => setText(target.value)} onBlur={leave} onKeyDown={({ key }) => {
          if (key === 'Enter') leave();
          if (key === 'Escape') setText(String(value));
        }} />
        <InputGroupAddon align="inline-end"><InputGroupButton size="icon-xs" aria-label={copy.pieceNumberMore(locale)} disabled={disabled || from >= most} onClick={() => step(1)}><PlusIcon /></InputGroupButton></InputGroupAddon>
      </InputGroup>
      {unit && <span className="text-xs text-muted-foreground">{unit}</span>}
    </span>
  );
}
