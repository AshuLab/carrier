import { cn } from 'cn';
import { ChevronDownIcon, ChevronUpIcon } from '@/components/icons';
import { Fragment, useEffect, useRef, useState, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Card, CardAction, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { useApprovalKeys } from '../../chat/useApprovalKeys.ts';

const locale = navigator.language;
type Props = { /** Seen when it is small. */ icon: ReactNode; title: string; subtitle: string; /** Out of the way, in one line. */ isSmall: boolean; setSmall(isSmall: boolean): void; children: ReactNode };

/** What a stopped epic asks of the person, over the ways to answer it. */
export function AskCard({ icon, title, subtitle, isSmall, setSmall, children }: Props) {
  const card = useRef<HTMLDivElement>(null);
  useApprovalKeys(card);
  if (isSmall) return <Button variant="outline" className="h-11 w-full justify-start [&>svg:first-child]:text-amber-500" aria-label={copy.chatApprovalShow(locale, { title })} onClick={() => setSmall(false)}>{icon}<span className="truncate">{title}</span><ChevronUpIcon className="ml-auto text-muted-foreground" /></Button>;
  return (
    <Card
      ref={card} size="sm" role="group" aria-label={title} className="bg-amber-500/8 ring-amber-500/30"
      onKeyDown={(event) => {
        if (event.key !== 'Escape') return;
        event.stopPropagation();
        setSmall(true);
      }}
    >
      <CardHeader>
        <CardTitle className="font-semibold wrap-anywhere">{title}</CardTitle>
        <CardDescription className="text-xs">{subtitle}</CardDescription>
        <CardAction><Button variant="secondary" size="icon-xs" aria-label={copy.chatApprovalMinimize(locale)} title={copy.chatApprovalMinimize(locale)} onClick={() => setSmall(true)}><ChevronDownIcon /></Button></CardAction>
      </CardHeader>
      <CardContent className="flex flex-col gap-3">{children}</CardContent>
    </Card>
  );
}

type Choice = { title: string; detail?: string };
type Choices = { options: Choice[]; isChosen(at: number): boolean; choose(at: number): void; disabled: boolean; /** The details are positions, which can be long: they are cut until the person asks for all. */ isLong?: boolean };

/** The ways to answer, by number: ⌃1 to ⌃9 pick one, and again takes it back. */
export function Choices({ options, isChosen, choose, disabled, isLong }: Choices) {
  const [isWhole, setWhole] = useState(false);
  const [cut, setCut] = useState<Record<number, boolean>>({});
  return (
    <div className="-mx-2 flex flex-col">
      {options.map(({ title, detail }, at) => (
        <Fragment key={at}>
          {at > 0 && <Separator className="mx-2 data-horizontal:w-auto" />}
          <Button data-key={at + 1} title={at < 9 ? `⌃${at + 1}` : undefined} variant={isChosen(at) ? 'secondary' : 'ghost'} aria-pressed={isChosen(at)} disabled={disabled} size="row" className="items-start gap-2.5 py-2" onClick={() => choose(at)}>
            <span aria-hidden className={cn('flex size-5 shrink-0 items-center justify-center rounded-full bg-foreground/10 text-xs text-muted-foreground tabular-nums', isChosen(at) && 'bg-primary text-primary-foreground')}>{at + 1}</span>
            <span className="flex min-w-0 flex-col gap-0.5 wrap-anywhere">
              <span className="font-medium">{title}</span>
              {detail && <Detail isCut={isLong === true && isWhole === false} told={(isCut) => setCut((now) => ({ ...now, [at]: isCut }))}>{detail}</Detail>}
            </span>
          </Button>
        </Fragment>
      ))}
      {isLong && (isWhole || Object.values(cut).some(Boolean)) && <Button variant="outline" size="xs" className="mt-1 ml-9 self-start" onClick={() => setWhole(isWhole === false)}>{copy.epicsAnswerShowPositions(locale, { open: isWhole ? 'shown' : 'other' })}</Button>}
    </div>
  );
}

function Detail({ isCut, told, children }: { isCut: boolean; told(isCut: boolean): void; children: string }) {
  const words = useRef<HTMLSpanElement>(null);
  useEffect(() => {
    if (isCut === false) return;
    const look = new ResizeObserver(() => told(words.current!.scrollHeight > words.current!.clientHeight + 1));
    look.observe(words.current!);
    return () => look.disconnect();
  }, [isCut, children]);
  return <span ref={words} className={cn('text-xs whitespace-pre-line text-muted-foreground', isCut && 'line-clamp-4')}>{children}</span>;
}
