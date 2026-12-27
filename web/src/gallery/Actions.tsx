import { ArchiveIcon, CopyIcon, PlusIcon, SettingsIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { ButtonGroup } from '@/components/ui/button-group';
import { ContextMenu, ContextMenuContent, ContextMenuItem, ContextMenuTrigger } from '@/components/ui/context-menu';
import { DropdownMenu, DropdownMenuCheckboxItem, DropdownMenuContent, DropdownMenuGroup, DropdownMenuItem, DropdownMenuLabel, DropdownMenuSeparator, DropdownMenuShortcut, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { Kbd, KbdGroup } from '@/components/ui/kbd';
import { Spinner } from '@/components/ui/spinner';
import { Toggle } from '@/components/ui/toggle';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip';
import { Piece } from './Piece.tsx';

const variants = ['default', 'secondary', 'outline', 'ghost', 'link', 'destructive'] as const;

export function Actions() {
  return (
    <>
      <Piece name="Button">{variants.map((variant) => <Button key={variant} variant={variant}>{variant}</Button>)}</Piece>
      <Piece name="Button sizes and states">
        <Button size="xs">Extra small</Button>
        <Button size="sm">Small</Button>
        <Button>Normal</Button>
        <Button size="lg">Large</Button>
        <Button disabled>Disabled</Button>
        <Button disabled><Spinner /> Saving</Button>
        <Button><PlusIcon /> New session</Button>
      </Piece>
      <Piece name="Icon button, Tooltip, Kbd">
        <Tooltip>
          <TooltipTrigger render={<Button variant="ghost" size="icon" aria-label="Settings" />}><SettingsIcon /></TooltipTrigger>
          <TooltipContent>Settings <Kbd>⌘,</Kbd></TooltipContent>
        </Tooltip>
        <KbdGroup><Kbd>⌘</Kbd><Kbd>K</Kbd></KbdGroup>
      </Piece>
      <Piece name="Button group, Toggle, Toggle group">
        <ButtonGroup>
          <Button variant="outline"><CopyIcon /> Copy</Button>
          <Button variant="outline"><ArchiveIcon /> Archive</Button>
        </ButtonGroup>
        <Toggle variant="outline">Pinned</Toggle>
        <ToggleGroup variant="outline" defaultValue={['project']}>
          <ToggleGroupItem value="project">Project</ToggleGroupItem>
          <ToggleGroupItem value="status">Status</ToggleGroupItem>
          <ToggleGroupItem value="date">Date</ToggleGroupItem>
        </ToggleGroup>
      </Piece>
      <Piece name="Menu, Context menu">
        <DropdownMenu>
          <DropdownMenuTrigger render={<Button variant="outline" />}>Session menu</DropdownMenuTrigger>
          <DropdownMenuContent className="w-52">
            <DropdownMenuGroup>
              <DropdownMenuLabel>Session</DropdownMenuLabel>
              <DropdownMenuItem>Rename <DropdownMenuShortcut>⌘R</DropdownMenuShortcut></DropdownMenuItem>
              <DropdownMenuItem disabled>Fork</DropdownMenuItem>
              <DropdownMenuCheckboxItem defaultChecked>Pinned</DropdownMenuCheckboxItem>
            </DropdownMenuGroup>
            <DropdownMenuSeparator />
            <DropdownMenuItem variant="destructive">Delete</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
        <ContextMenu>
          <ContextMenuTrigger className="rounded-lg border border-dashed px-6 py-2 text-sm">Right click here</ContextMenuTrigger>
          <ContextMenuContent>
            <ContextMenuItem>Open</ContextMenuItem>
            <ContextMenuItem>Archive</ContextMenuItem>
          </ContextMenuContent>
        </ContextMenu>
      </Piece>
      <Piece name="Badge">
        <Badge>Working</Badge>
        <Badge variant="secondary">Draft</Badge>
        <Badge variant="outline">main</Badge>
        <Badge variant="destructive">Failed</Badge>
      </Piece>
    </>
  );
}
