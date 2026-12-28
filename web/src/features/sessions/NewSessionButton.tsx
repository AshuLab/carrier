import { ChevronDownIcon, PencilIcon, PlusIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { ButtonGroup } from '@/components/ui/button-group';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../core/copy/copy.generated.ts';
import { useScratch } from './useScratch.ts';
import type { App } from './useSessionDeeds.ts';

const locale = navigator.language;

/** Begins a session, and behind its arrow the one of no project. */
export function NewSessionButton(app: Pick<App, 'hosts' | 'where'>) {
  const scratch = useScratch(app);
  const { write } = app.where;
  return (
    <ButtonGroup>
      <Button className="rounded-l-full first:last:rounded-full" aria-label={copy.sessionsNew(locale)} onClick={write}><PlusIcon /><span className="max-md:hidden">{copy.sessionsNew(locale)}</span></Button>
      {scratch && <Separator orientation="vertical" className="bg-primary-foreground/25" />}
      {scratch && (
        <DropdownMenu>
          <DropdownMenuTrigger render={<Button size="icon" className="w-7 rounded-r-full!" aria-label={copy.hostMore(locale)} title={copy.hostMore(locale)} />}><ChevronDownIcon className="size-3.5" /></DropdownMenuTrigger>
          <DropdownMenuContent align="end" className="w-52">
            <DropdownMenuItem onClick={write}><PlusIcon />{copy.sessionsNew(locale)}</DropdownMenuItem>
            <DropdownMenuItem onClick={scratch}><PencilIcon />{copy.sessionsNewScratch(locale)}</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      )}
    </ButtonGroup>
  );
}
