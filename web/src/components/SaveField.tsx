import { useEffect, useState, type ComponentProps } from 'react';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';

type Props = { label: string; value: string; save(value: string): void; lines?: number } & Pick<ComponentProps<'input'>, 'id' | 'placeholder' | 'disabled' | 'maxLength' | 'className' | 'inputMode'>;

/** A text that is saved when it is left or with Return (⌘Return with several lines); Esc puts back the saved one. */
export function SaveField({ label, value, save, lines, ...field }: Props) {
  const [text, setText] = useState(value);
  useEffect(() => setText(value), [value]);
  const leave = () => void (text !== value && save(text));
  const shared = { ...field, 'aria-label': label, value: text, onBlur: leave };
  const press = (event: React.KeyboardEvent, isSave: boolean) => {
    if (event.nativeEvent.isComposing) return;
    if (event.key === 'Escape') setText(value);
    if (isSave) leave();
  };
  if (lines === undefined) return <Input {...shared} onChange={({ target }) => setText(target.value)} onKeyDown={(event) => press(event, event.key === 'Enter')} />;
  return <Textarea {...(shared as ComponentProps<typeof Textarea>)} rows={lines} onChange={({ target }) => setText(target.value)} onKeyDown={(event) => press(event, event.key === 'Enter' && (event.metaKey || event.ctrlKey))} />;
}
