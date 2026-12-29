import { useEffect, useSyncExternalStore, type ReactNode } from 'react';
import { StepPage } from '@/components/StepPage';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { toolRows, type Checks } from '../../core/machine/checks.ts';
import { agentsOf } from '../../core/onboarding/agents.ts';
import { accessesOf, agentShown, type Choices } from '../../core/onboarding/choices.ts';
import { onboardingSteps, type Onboarding } from '../../core/onboarding/onboarding.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { CarrierMark } from '../shell/CarrierMark.tsx';
import { AccessStep } from './AccessStep.tsx';
import { AgentsStep } from './AgentsStep.tsx';
import { LookStep } from './LookStep.tsx';
import { PermissionsStep } from './PermissionsStep.tsx';

const locale = navigator.language;
type Props = { flow: Onboarding; checks: Checks; choices: Choices; preferences: PreferencesStore };
type Step = { title: string; lead: string; content?: ReactNode; next?(): void; nextWords?: string; isBlocked?: boolean };

/** The first run: five steps, one at a time, that take the whole window, so nothing behind them acts. */
export function OnboardingPage({ flow, checks, choices, preferences }: Props) {
  const { step } = useSyncExternalStore(flow.subscribe, flow.state);
  const found = useSyncExternalStore(checks.subscribe, checks.state);
  const chosen = useSyncExternalStore(choices.subscribe, choices.state);
  const hasAnswered = found.providers !== undefined && found.providers !== 'noAnswer';
  useEffect(() => void (hasAnswered && choices.load()), [choices, hasAnswered]);
  const agents = agentsOf(found.providers);
  const { situation, ready } = agents;
  const agent = agentShown(chosen, agents);
  const problem = chosen.problem && copy.onboardingNotSaved(locale, { reason: copy.sessionsSettingsSaveFailed(locale, { error: chosen.problem.message }) });
  const after = (saved: Promise<boolean>) => void saved.then((goesOn) => goesOn && flow.next());
  const { title, lead, content, next = flow.next, nextWords, isBlocked }: Step = {
    welcome: { title: copy.onboardingWelcomeTitle(locale), lead: copy.onboardingWelcomeLead(locale) },
    agents: {
      title: copy.onboardingAgentsTitle(locale, { which: situation }),
      lead: copy.onboardingAgentsLead(locale, { which: ready.length === 1 ? 'one' : situation }),
      content: <AgentsStep {...{ agents, problem }} git={toolRows(found).find(({ tool, state }) => tool === 'git' && state === 'missing')} chosen={agent} choose={(harness) => choices.choose({ agent: harness })} look={checks.look} />,
      next: () => after(choices.saveAgent(agents)),
      nextWords: agent === undefined ? copy.onboardingAgentsSkip(locale) : undefined,
      isBlocked: chosen.isSaving,
    },
    access: {
      title: copy.onboardingAccessTitle(locale),
      lead: copy.onboardingAccessLead(locale),
      content: <AccessStep accesses={accessesOf(chosen)} chosen={chosen.access} problem={problem} choose={(access) => choices.choose({ access })} />,
      next: () => after(choices.saveAccess()),
      isBlocked: chosen.access === undefined || chosen.isSaving,
    },
    look: { title: copy.onboardingLookTitle(locale), lead: copy.onboardingLookLead(locale), content: <LookStep preferences={preferences} /> },
    permissions: { title: copy.onboardingPermissionsTitle(locale), lead: copy.onboardingPermissionsLead(locale), content: <PermissionsStep flow={flow} />, next: flow.finish, nextWords: copy.onboardingStart(locale) },
  }[step];
  const isWelcome = step === 'welcome';
  return (
    <main className="relative h-svh overflow-y-auto">
      <div className="window-bar fixed inset-x-0 top-0 h-13" />
      <StepPage
        {...{ step, title, lead, next, nextWords, isBlocked }}
        at={onboardingSteps.indexOf(step)}
        total={onboardingSteps.length}
        icon={isWelcome && <span aria-hidden className="flex size-20 items-center justify-center rounded-3xl bg-foreground text-background shadow-lg"><CarrierMark className="w-12" /></span>}
        back={isWelcome ? undefined : flow.back}
        more={isWelcome && <Button type="button" variant="ghost" onClick={flow.finish}>{copy.onboardingSkip(locale)}</Button>}
      >
        {content}
      </StepPage>
    </main>
  );
}
