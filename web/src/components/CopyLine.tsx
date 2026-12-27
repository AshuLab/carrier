import { CheckIcon, CopyIcon } from '@/components/icons';
import { useState } from 'react';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';
import * as copy from '../core/copy/copy.generated.ts';

const locale = navigator.language;

/** A line to take somewhere else: a command, an address. */
export function CopyLine({ text, label = text }: { text: string; label?: string }) {
  const [isCopied, setCopied] = useState(false);
  const take = () => void navigator.clipboard.writeText(text).then(() => {
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  });
  return (
    <InputGroup>
      <InputGroupInput readOnly aria-label={label} title={text} value={text} className="font-mono text-xs" onFocus={({ target }) => target.select()} />
      <InputGroupAddon align="inline-end"><InputGroupButton onClick={take}>{isCopied ? <CheckIcon /> : <CopyIcon />}{isCopied ? copy.pieceCopied(locale) : copy.onboardingCopy(locale)}</InputGroupButton></InputGroupAddon>
    </InputGroup>
  );
}
