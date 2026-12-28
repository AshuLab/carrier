import { ArrowLeftIcon, ArrowRightIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import * as copy from '../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
type Props = {
  /** Another one is another step: it comes in, and the first of its controls is the way on. */
  step: string;
  at: number;
  total: number;
  icon?: ReactNode;
  title: string;
  lead: ReactNode;
  children?: ReactNode;
  back?(): void;
  next(): void;
  nextWords?: string;
  isBlocked?: boolean;
  /** Under the way on: another way out. */
  more?: ReactNode;
};

/** A step of something that is set up one page at a time. */
export function StepPage({ step, at, total, icon, title, lead, children, back, next, nextWords = copy.onboardingContinue(locale), isBlocked, more }: Props) {
  return (
    <>
      <p role="status" className="sr-only">{copy.onboardingStepPosition(locale, { step: at + 1, total })}</p>
      <form
        key={step}
        className="mx-auto flex min-h-full w-full max-w-2xl animate-in flex-col items-center justify-center gap-6 px-6 pt-16 pb-10 duration-300 fade-in slide-in-from-bottom-2 motion-reduce:animate-none"
        onSubmit={(event) => {
          event.preventDefault();
          if (isBlocked !== true) next();
        }}
      >
        {icon}
        <div className="max-w-md text-center text-balance">
          <h1 className="text-2xl font-semibold tracking-tight">{title}</h1>
          <div className="mt-1.5 text-sm text-muted-foreground">{lead}</div>
        </div>
        {children && <div className="flex w-full flex-col gap-5">{children}</div>}
        <div className="flex flex-col items-center gap-2">
          <div className="flex items-center gap-2">
            {back && <Button type="button" variant="secondary" size="icon-lg" aria-label={copy.onboardingBack(locale)} title={copy.onboardingBack(locale)} onClick={back}><ArrowLeftIcon /></Button>}
            <Button autoFocus type="submit" size="lg" disabled={isBlocked}>{nextWords}<ArrowRightIcon /></Button>
          </div>
          {more}
        </div>
        <ol aria-hidden className="flex gap-1.5">{Array.from({ length: total }, (_, index) => <li key={index} className={index === at ? 'h-1.5 w-5 rounded-full bg-primary transition-all' : 'size-1.5 rounded-full bg-foreground/20'} />)}</ol>
      </form>
    </>
  );
}
