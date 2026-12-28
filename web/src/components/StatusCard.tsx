import { cn } from 'cn';
import type { ReactNode } from 'react';
import { CheckIcon, MinusIcon, TriangleAlertIcon } from '@/components/icons';
import { Card } from '@/components/ui/card';

const looks = { good: ['bg-green-500', CheckIcon], attention: ['bg-amber-500', TriangleAlertIcon], quiet: ['bg-muted-foreground/50', MinusIcon] } as const;

/** Whether what a page is about works, at its top: the answer, what it rests on, and what to do about it. */
export function StatusCard({ tone, title, action, children }: { tone: keyof typeof looks; title: string; /** At the end of the title. */ action?: ReactNode; children?: ReactNode }) {
  const [fill, Icon] = looks[tone];
  return (
    <Card className="flex-row items-center gap-3.5 bg-foreground/5! p-4 ring-0">
      <span aria-hidden className={cn('flex size-9 shrink-0 items-center justify-center self-start rounded-full text-white [&_svg]:size-5', fill)}><Icon /></span>
      <div className="flex min-w-0 flex-1 flex-col items-start gap-1.5"><h2 role="status" className="text-base leading-tight font-semibold">{title}</h2>{children && <div className="flex flex-col items-start gap-1 text-xs text-muted-foreground">{children}</div>}</div>
      {action}
    </Card>
  );
}
