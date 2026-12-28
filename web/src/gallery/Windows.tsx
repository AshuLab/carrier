import { InboxIcon, InfoIcon } from '@/components/icons';
import { Alert, AlertDescription, AlertTitle } from '@/components/ui/alert';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger } from '@/components/ui/alert-dialog';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle, DialogTrigger } from '@/components/ui/dialog';
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@/components/ui/empty';
import { HoverCard, HoverCardContent, HoverCardTrigger } from '@/components/ui/hover-card';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { Progress } from '@/components/ui/progress';
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle, SheetTrigger } from '@/components/ui/sheet';
import { Skeleton } from '@/components/ui/skeleton';
import { toast } from '@/components/ui/toast';
import { Piece } from './Piece.tsx';

const outline = <Button variant="outline" />;

export function Windows() {
  return (
    <>
      <Piece name="Dialog, Alert dialog, Sheet">
        <Dialog>
          <DialogTrigger render={outline}>Dialog</DialogTrigger>
          <DialogContent>
            <DialogHeader>
              <DialogTitle>Rename the session</DialogTitle>
              <DialogDescription>The name is seen on every device.</DialogDescription>
            </DialogHeader>
          </DialogContent>
        </Dialog>
        <AlertDialog>
          <AlertDialogTrigger render={outline}>Alert dialog</AlertDialogTrigger>
          <AlertDialogContent>
            <AlertDialogHeader>
              <AlertDialogTitle>Delete this session?</AlertDialogTitle>
              <AlertDialogDescription>Its messages cannot be brought back.</AlertDialogDescription>
            </AlertDialogHeader>
            <AlertDialogFooter>
              <AlertDialogCancel>Cancel</AlertDialogCancel>
              <AlertDialogAction variant="destructive">Delete</AlertDialogAction>
            </AlertDialogFooter>
          </AlertDialogContent>
        </AlertDialog>
        <Sheet>
          <SheetTrigger render={outline}>Sheet</SheetTrigger>
          <SheetContent>
            <SheetHeader>
              <SheetTitle>Files</SheetTitle>
              <SheetDescription>A panel from the side.</SheetDescription>
            </SheetHeader>
          </SheetContent>
        </Sheet>
      </Piece>
      <Piece name="Popover, Hover card, Toast">
        <Popover>
          <PopoverTrigger render={outline}>Popover</PopoverTrigger>
          <PopoverContent>What is left of the quota.</PopoverContent>
        </Popover>
        <HoverCard>
          <HoverCardTrigger render={<a href="#epic" className="text-sm underline" />}>Hover card</HoverCardTrigger>
          <HoverCardContent>A summary of the epic.</HoverCardContent>
        </HoverCard>
        <Button variant="outline" onClick={() => toast.add({ type: 'success', title: 'Session archived', description: 'It is in the Archive.' })}>Toast</Button>
      </Piece>
      <Piece name="Alert">
        <Alert><InfoIcon /><AlertTitle>The service is not running</AlertTitle><AlertDescription>Start it to see your sessions.</AlertDescription></Alert>
        <Alert variant="destructive"><InfoIcon /><AlertTitle>This host does not answer</AlertTitle><AlertDescription>Trying again.</AlertDescription></Alert>
      </Piece>
      <Piece name="Progress, Skeleton">
        <Progress value={64} className="w-60" aria-label="Quota" />
        <Skeleton className="h-4 w-40" />
      </Piece>
      <Piece name="Empty">
        <Empty className="border">
          <EmptyHeader>
            <EmptyMedia variant="icon"><InboxIcon /></EmptyMedia>
            <EmptyTitle>No sessions</EmptyTitle>
            <EmptyDescription>Start one to see it here.</EmptyDescription>
          </EmptyHeader>
        </Empty>
      </Piece>
    </>
  );
}
