import { useEffect, useState, type ReactNode } from 'react';
import { CheckIcon, CopyIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { useNow } from '@/hooks/use-now';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { timeAgoWords } from '../../core/preferences/time.ts';

const locale = navigator.language;
const HOUR = 3_600_000;
const look = 'text-muted-foreground [&_svg]:size-3.5!';

/** Something to do with a message, under it. */
export const MessageTool = ({ words, onClick, children }: { words: string; onClick(): void; children: ReactNode }) => (
  <Button variant="ghost" size="icon-xs" className={look} aria-label={words} title={words} onClick={onClick}>{children}</Button>
);

/** Whether something was just copied, for the green tick. */
export function useCopied() {
  const [isCopied, setCopied] = useState(false);
  useEffect(() => {
    if (isCopied === false) return;
    const timer = setTimeout(() => setCopied(false), 2000);
    return () => clearTimeout(timer);
  }, [isCopied]);
  return { isCopied, copyOut: (words: string) => void navigator.clipboard.writeText(words).then(() => setCopied(true)) };
}

/** Copies a message as it was written, or, when it has a `plain` text too, asks which of the two. */
export function CopyTool({ copied: { isCopied, copyOut }, text, plain }: { copied: ReturnType<typeof useCopied>; text: string; plain?(): string }) {
  const words = isCopied ? copy.chatCopied(locale) : copy.chatCopyMessage(locale);
  const icon = isCopied ? <CheckIcon className="text-green-600 dark:text-green-400" /> : <CopyIcon />;
  if (plain === undefined) return <MessageTool words={words} onClick={() => copyOut(text)}>{icon}</MessageTool>;
  return (
    <DropdownMenu>
      <DropdownMenuTrigger render={<Button variant="ghost" size="icon-xs" className={look} aria-label={words} title={words} />}>{icon}</DropdownMenuTrigger>
      <DropdownMenuContent className="w-44">
        <DropdownMenuItem onClick={() => copyOut(text)}>{copy.chatCopyAsMarkdown(locale)}</DropdownMenuItem>
        <DropdownMenuItem onClick={() => copyOut(plain())}>{copy.chatCopyAsPlainText(locale)}</DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}

/** When it was; it counts while a minute more is seen. */
export const Ago = ({ at, chosen }: { at: number; chosen: Preferences }) => <span className="shrink-0 font-normal tabular-nums" title={new Date(at).toLocaleString(locale)}>{timeAgoWords(at, useNow(Date.now() - at < HOUR), chosen, locale)}</span>;
