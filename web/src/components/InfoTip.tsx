import { InfoIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import * as copy from '../../../src/client/copy/copy.generated.ts';

/** More about the words beside it, for who wants it. */
export const InfoTip = ({ children }: { children: string }) => (
  <Popover>
    <PopoverTrigger render={<Button type="button" variant="ghost" size="icon-xs" className="-my-1 inline-flex align-middle text-muted-foreground" aria-label={copy.pieceNumberMore(navigator.language)} />}><InfoIcon /></PopoverTrigger>
    <PopoverContent className="w-72 text-sm wrap-anywhere whitespace-pre-line">{children}</PopoverContent>
  </Popover>
);
