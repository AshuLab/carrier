import { useRef, type ReactNode } from 'react';
import { CopyIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { Table } from '@/components/ui/table';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { asTabs } from './table-text.ts';

const locale = navigator.language;

/** A table with a menu to copy it: as it was written, or with tabs, which a spreadsheet takes. */
export function CopiedTable({ written, children }: { written(): string; children: ReactNode }) {
  const box = useRef<HTMLDivElement>(null);
  const cells = () => [...(box.current?.querySelectorAll('tr') ?? [])].map((row) => [...row.cells].map(({ textContent }) => textContent ?? ''));
  const take = (text: string) => void navigator.clipboard.writeText(text);
  return (
    <div ref={box} className="group/table relative">
      <Table>{children}</Table>
      <DropdownMenu>
        <DropdownMenuTrigger render={<Button variant="secondary" size="icon-sm" className="absolute top-1 right-1 opacity-0 group-hover/table:opacity-100 focus-visible:opacity-100 data-popup-open:opacity-100 pointer-coarse:opacity-100" aria-label={copy.chatTableCopy(locale)} title={copy.chatTableCopy(locale)} />}><CopyIcon /></DropdownMenuTrigger>
        <DropdownMenuContent align="end" className="w-auto">
          <DropdownMenuItem onClick={() => take(asTabs(cells()))}>{copy.chatTableCopyForSpreadsheet(locale)}</DropdownMenuItem>
          <DropdownMenuItem onClick={() => take(written())}>{copy.chatCopyAsMarkdown(locale)}</DropdownMenuItem>
        </DropdownMenuContent>
      </DropdownMenu>
    </div>
  );
}
