import { CheckIcon, CopyIcon } from '@/components/icons';
import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';
import * as copy from '../core/copy/copy.generated.ts';

const locale = navigator.language;

/** A line to take somewhere else: a command, an address. */
export function CopyLine({ text, label = text, full, isInline, hidesText }: { text: string; /** At the end of its row, in the place of a control. */ isInline?: boolean; /** What it copies is already said in its row. */ hidesText?: boolean; label?: string; /** What is copied, when the line shows less than it. */ full?: () => Promise<string | undefined> }) {
  const [isCopied, setCopied] = useState(false);
  const take = async () => {
    const taken = full ? await full() : text;
    if (taken === undefined) return;
    await navigator.clipboard.writeText(taken);
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  };
  const words = isCopied ? copy.pieceCopied(locale) : copy.onboardingCopy(locale);
  if (isInline) {
    return (
      <span className="flex min-w-0 items-center gap-2">
        {hidesText || <span className="truncate font-mono text-xs text-muted-foreground select-text" title={text}>{text}</span>}
        <Button type="button" size="sm" variant="secondary" className="rounded-full" aria-label={`${words}: ${label}`} onClick={() => void take()}>{words}</Button>
      </span>
    );
  }
  return (
    <InputGroup>
      <InputGroupInput readOnly aria-label={label} title={text} value={text} className="font-mono text-xs" onFocus={({ target }) => target.select()} />
      <InputGroupAddon align="inline-end"><InputGroupButton onClick={() => void take()}>{isCopied ? <CheckIcon /> : <CopyIcon />}{words}</InputGroupButton></InputGroupAddon>
    </InputGroup>
  );
}
