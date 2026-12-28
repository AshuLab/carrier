import { CircleCheckIcon, CircleIcon, RefreshCwIcon } from '@/components/icons';
import { useEffect, useMemo, useState, type ReactNode } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { InfoTip } from '@/components/InfoTip';
import { Notice } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { StepPage } from '@/components/StepPage';
import { Button } from '@/components/ui/button';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { SetupDraft } from '../../../core/fleet/setup/draft.ts';
import type { SetupFacts } from '../../../core/fleet/setup/facts.ts';
import { fleetSetup, stepsOf, type FleetSetupStore, type SetupStep } from '../../../core/fleet/setup/setup.ts';
import type { SettingsPage } from '../../../core/preferences/capabilities.ts';
import type { Settings } from '../../../core/settings/settings.ts';
import { useResource } from '../../useResource.ts';
import { AccountsStep } from './AccountsStep.tsx';
import { IdentitiesStep } from './IdentitiesStep.tsx';
import { ReposStep } from './ReposStep.tsx';
import { outcomeWords, summaryLead, summaryRows } from './setup-words.ts';
import { WhoStep } from './WhoStep.tsx';

const locale = navigator.language;
export type StepProps = { facts: SetupFacts; draft: SetupDraft; setup: FleetSetupStore; /** Reads again what this machine has. */ checkAgain: ReactNode; openSettings(page: SettingsPage): void };
type Props = { host: Host; settings: Settings; openSettings(page: SettingsPage): void };

/** The first setup of Fleet. The home takes its place once the file is there. */
export function FleetSetupPage({ host: { catalog }, settings, openSettings }: Props) {
  const setup = useMemo(() => fleetSetup(settings, catalog), [settings, catalog]);
  const { step, facts, draft, creating, outcome } = useResource(setup);
  const [isLooking, setLooking] = useState(false);
  const isMade = outcome?.is === 'created' || outcome?.is === 'alreadySetUp';
  const look = async () => {
    setLooking(true);
    await Promise.allSettled([settings.setup.refresh(), settings.accounts.refresh()]);
    setLooking(false);
  };
  useEffect(() => void (isMade && settings.fleet.refresh()), [isMade, settings]);
  // the person signs in, makes a bot or adds a project somewhere else and comes back
  useEffect(() => {
    const back = () => void look();
    addEventListener('focus', back);
    return () => removeEventListener('focus', back);
  }, [settings]);
  if (facts === undefined || draft === undefined) return <EmptyState isLoading title={copy.chatLoading(locale)} />;

  const steps = stepsOf(draft.mode);
  const props: StepProps = {
    facts, draft, setup, openSettings,
    checkAgain: <Button type="button" variant="outline" size="sm" disabled={isLooking} onClick={() => void look()}><RefreshCwIcon className={isLooking ? 'animate-spin motion-reduce:animate-none' : ''} />{copy.pieceCheckAgain(locale)}</Button>,
  };
  const pages: Record<SetupStep, { title: string; lead: string; tip?: string; content: ReactNode }> = {
    who: { title: copy.fleetSetupWhoTitle(locale), lead: copy.fleetSetupWhoLead(locale), tip: copy.fleetTipMebots(locale), content: <WhoStep {...props} /> },
    identities: { title: copy.fleetSetupIdsTitle(locale), lead: copy.fleetSetupIdsLead(locale), tip: copy.fleetTipIds(locale), content: <IdentitiesStep {...props} /> },
    accounts: { title: copy.fleetSetupProviderTitle(locale), ...accountsLead(facts), content: <AccountsStep {...props} /> },
    repos: { title: copy.fleetSetupReposTitle(locale), lead: copy.fleetSetupReposLead(locale), tip: copy.fleetTipReady(locale), content: <ReposStep {...props} /> },
    summary: {
      title: copy.fleetSetupSummaryTitle(locale), lead: summaryLead(draft, facts),
      content: <RowGroup>{summaryRows(draft, facts).map(({ title, detail, isReady }) => <Row key={title} icon={isReady ? <CircleCheckIcon className="text-green-600" /> : <CircleIcon />} title={title} detail={detail} />)}</RowGroup>,
    },
  };
  const { title, lead, tip, content } = pages[step];
  const isLast = step === 'summary';
  const said = outcome && outcomeWords(outcome);
  return (
    <div className="h-full overflow-y-auto">
      <StepPage
        {...{ step, title }}
        at={steps.indexOf(step)} total={steps.length}
        lead={<>{lead}{tip && <InfoTip>{tip}</InfoTip>}</>}
        back={step === 'who' ? undefined : setup.back}
        next={isLast ? () => void setup.finish() : setup.next}
        nextWords={isLast ? copy.fleetSetupFinish(locale) : undefined}
        isBlocked={creating || (isLast && setup.canFinish() === false)}
        more={step !== 'who' && isLast === false && <span className="flex items-center"><Button type="button" variant="ghost" disabled={creating || setup.canFinish() === false} onClick={() => void setup.finish()}>{copy.fleetSetupSkip(locale)}</Button><InfoTip>{copy.fleetTipSkip(locale)}</InfoTip></span>}
      >
        {said && <Notice title={said.title} isProblem={outcome.is === 'failed'}>{said.detail}</Notice>}
        {content}
      </StepPage>
    </div>
  );
}

const accountsLead = ({ accounts }: SetupFacts) =>
  accounts.length === 0 ? { lead: copy.fleetSetupProviderLeadNone(locale) } : { lead: accounts.length === 1 ? copy.fleetSetupProviderLeadOne(locale) : copy.fleetSetupProviderLead(locale), tip: copy.fleetTipStarts(locale) };
