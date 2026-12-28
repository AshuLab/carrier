import { cn } from 'cn';
import { Children, Fragment, isValidElement, type ReactNode } from 'react';
import { ButtonGroup } from '@/components/ui/button-group';
import { Separator } from '@/components/ui/separator';
import { GlowEdge } from './GlowEdge.tsx';

/** The buttons of a header that go together, with a line between them. Theirs are `ghost`, and as round as it. */
export function Capsule({ isWorking, className, children }: { /** Something of it goes on now. */ isWorking?: boolean; className?: string; children: ReactNode }) {
  const parts = Children.toArray(children);
  if (parts.length === 0) return null;
  return (
    <ButtonGroup className={cn('relative shrink-0 items-center rounded-full bg-secondary p-0.5 *:data-[slot=button]:rounded-full!', className)}>
      {parts.map((part, at) => <Fragment key={isValidElement(part) ? part.key : at}>{at > 0 && <Separator orientation="vertical" className="my-2 bg-foreground/15" />}{part}</Fragment>)}
      {isWorking && <GlowEdge is="working" />}
    </ButtonGroup>
  );
}
