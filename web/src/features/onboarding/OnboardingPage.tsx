import { CheckIcon } from '@/components/icons';
import { useSyncExternalStore, type ReactNode } from 'react';
import { StepPage } from '@/components/StepPage';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { toolRows, type Checks } from '../../core/machine/checks.ts';
import { onboardingSteps, type Onboarding } from '../../core/onboarding/onboarding.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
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
      <StepPage
        {...{ step, at, title, lead }}
        total={onboardingSteps.length}
        icon={isEdge && (
          <span aria-hidden className="relative flex size-20 items-center justify-center rounded-3xl bg-foreground text-background shadow-lg">
            <CarrierMark className="w-12" />
            {step === 'done' && <CheckIcon className="absolute -right-2 -bottom-2 size-7 rounded-full border-3 border-background bg-emerald-600 p-1 text-white" />}
          </span>
        )}
        back={isEdge ? undefined : flow.back}
        next={step === 'done' ? flow.finish : flow.next}
        nextWords={step === 'done' ? copy.onboardingStart(locale) : undefined}
        more={step === 'welcome' && <Button type="button" variant="ghost" onClick={flow.finish}>{copy.onboardingSkip(locale)}</Button>}
      >
        {content}
      </StepPage>
    </main>
  );
}
