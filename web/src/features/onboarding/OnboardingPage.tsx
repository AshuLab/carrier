import { ArrowLeftIcon, ArrowRightIcon, CheckIcon } from 'lucide-react';
import { useSyncExternalStore, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import * as copy from '../../core/copy/copy.generated.ts';
import { toolRows, type Checks } from '../../core/machine/checks.ts';
import { onboardingSteps, type Onboarding } from '../../core/onboarding/onboarding.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { CarrierMark } from '../shell/CarrierMark.tsx';
import { HowItFits } from './HowItFits.tsx';
import { LookStep } from './LookStep.tsx';
import { PermissionsStep } from './PermissionsStep.tsx';
import { ToolsStep } from './ToolsStep.tsx';
import { doneWords } from './words.ts';

const locale = navigator.language;
type Props = { flow: Onboarding; checks: Checks; preferences: PreferencesStore };

/** The first run: five steps, one at a time, that take the whole window, so nothing behind them acts. */
export function OnboardingPage({ flow, checks, preferences }: Props) {
  const { step } = useSyncExternalStore(flow.subscribe, flow.state);
  const rows = toolRows(useSyncExternalStore(checks.subscribe, checks.state));
  const at = onboardingSteps.indexOf(step);
  const done = doneWords(rows, locale);
  const { title, lead, content }: { title: string; lead: string; content?: ReactNode } = {
    welcome: { title: copy.onboardingWelcomeTitle(locale), lead: copy.onboardingWelcomeLead(locale) },
    look: { title: copy.onboardingLookTitle(locale), lead: copy.onboardingLookLead(locale), content: <LookStep preferences={preferences} /> },
    tools: { title: copy.onboardingToolsTitle(locale), lead: copy.onboardingToolsLead(locale), content: <ToolsStep rows={rows} look={checks.look} /> },
    permissions: { title: copy.onboardingPermissionsTitle(locale), lead: copy.onboardingPermissionsLead(locale), content: <PermissionsStep flow={flow} /> },
    done: { ...done, content: <HowItFits /> },
  }[step];
  const isEdge = step === 'welcome' || step === 'done';
  return (
    <main className="relative h-svh overflow-y-auto">
      <div className="window-bar fixed inset-x-0 top-0 h-13" />
      <p role="status" className="sr-only">{copy.onboardingStepPosition(locale, { step: at + 1, total: onboardingSteps.length })}</p>
      <form
        key={step}
        className="mx-auto flex min-h-full w-full max-w-2xl animate-in flex-col items-center justify-center gap-6 px-6 pt-16 pb-10 duration-300 fade-in slide-in-from-bottom-2 motion-reduce:animate-none"
        onSubmit={(event) => {
          event.preventDefault();
          if (step === 'done') flow.finish();
          else flow.next();
        }}
      >
        {isEdge && (
          <span aria-hidden className="relative flex size-20 items-center justify-center rounded-3xl bg-foreground text-background shadow-lg">
            <CarrierMark className="w-12" />
            {step === 'done' && <CheckIcon className="absolute -right-2 -bottom-2 size-7 rounded-full border-3 border-background bg-emerald-600 p-1 text-white" />}
          </span>
        )}
        <div className="max-w-md text-center text-balance">
          <h1 className="text-2xl font-semibold tracking-tight">{title}</h1>
          <p className="mt-1.5 text-sm text-muted-foreground">{lead}</p>
        </div>
        {content && <div className="flex w-full flex-col gap-5">{content}</div>}
        <div className="flex flex-col items-center gap-2">
          <div className="flex items-center gap-2">
            {at > 0 && step !== 'done' && <Button type="button" variant="secondary" size="icon-lg" aria-label={copy.onboardingBack(locale)} title={copy.onboardingBack(locale)} onClick={flow.back}><ArrowLeftIcon /></Button>}
            <Button autoFocus type="submit" size="lg">{step === 'done' ? copy.onboardingStart(locale) : copy.onboardingContinue(locale)}<ArrowRightIcon /></Button>
          </div>
          {step === 'welcome' && <Button type="button" variant="ghost" onClick={flow.finish}>{copy.onboardingSkip(locale)}</Button>}
        </div>
        <ol aria-hidden className="flex gap-1.5">{onboardingSteps.map((one, index) => <li key={one} className={index === at ? 'h-1.5 w-5 rounded-full bg-primary transition-all' : 'size-1.5 rounded-full bg-foreground/20'} />)}</ol>
      </form>
    </main>
  );
}
