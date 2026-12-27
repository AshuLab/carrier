import { CheckIcon, CopyIcon } from '@/components/icons';
import { useState } from 'react';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';
import * as copy from '../core/copy/copy.generated.ts';

const locale = navigator.language;

/** A line to take somewhere else: a command, an address. */
export function CopyLine({ text, label = text, full }: { text: string; label?: string; /** What is copied, when the line shows less than it. */ full?: () => Promise<string | undefined> }) {
  const [isCopied, setCopied] = useState(false);
  const take = async () => {
    const taken = full ? await full() : text;
    if (taken === undefined) return;
    await navigator.clipboard.writeText(taken);
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  };
  return (
    <InputGroup>
      <InputGroupInput readOnly aria-label={label} title={text} value={text} className="font-mono text-xs" onFocus={({ target }) => target.select()} />
      <InputGroupAddon align="inline-end"><InputGroupButton onClick={() => void take()}>{isCopied ? <CheckIcon /> : <CopyIcon />}{isCopied ? copy.pieceCopied(locale) : copy.onboardingCopy(locale)}</InputGroupButton></InputGroupAddon>
    </InputGroup>
  );
}
