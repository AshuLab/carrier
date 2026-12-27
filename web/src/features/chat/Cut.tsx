import type { ReactNode } from 'react';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { Marker, MarkerContent, MarkerIcon } from '@/components/ui/marker';

/** A line across the conversation where something changed; pressed, it says what it means. */
export function Cut({ icon, children, detail, action }: { icon: ReactNode; children: ReactNode; detail?: string; action?: ReactNode }) {
  const face = <><MarkerIcon>{icon}</MarkerIcon><MarkerContent>{children}</MarkerContent></>;
  return (
    <Collapsible className="flex flex-col items-center gap-2">
      {detail ? <Marker variant="separator" render={<CollapsibleTrigger className="cursor-pointer" />}>{face}</Marker> : <Marker variant="separator">{face}</Marker>}
      {detail && <CollapsibleContent className="max-w-prose text-center text-sm text-muted-foreground">{detail}</CollapsibleContent>}
      {action}
    </Collapsible>
  );
}
