import type { ReactNode } from 'react';
import { CodeBlock, CodeBlockActions, CodeBlockCopyButton, CodeBlockHeader, CodeBlockTitle } from '@/components/ui/code-block';

type Props = { title: ReactNode; /** What Copy takes. */ copies: string; /** Beside the title: why it is not what was asked for. */ note?: ReactNode; /** Before Copy, always in sight. */ actions?: ReactNode; children: ReactNode };

/** Code, what a command gave or a drawing, under a band that says what it is. */
export const CodePanel = ({ title, copies, note, actions, children }: Props) => (
  <CodeBlock className="rounded-xl border-foreground/8 bg-foreground/3 dark:bg-black/25">
    <CodeBlockHeader className="min-h-9 bg-foreground/4 py-1.5! pr-2 pl-3.5!">
      <CodeBlockTitle className="text-xs font-normal text-muted-foreground">{title}</CodeBlockTitle>
      {note}
      <CodeBlockActions className="my-0 me-0">
        {actions}
        <CodeBlockCopyButton value={copies} className="opacity-0 transition-opacity group-focus-within/code-block:opacity-100 group-hover/code-block:opacity-100 pointer-coarse:opacity-100" />
      </CodeBlockActions>
    </CodeBlockHeader>
    {children}
  </CodeBlock>
);
