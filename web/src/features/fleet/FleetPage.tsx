import { PauseIcon, PlayIcon, PowerIcon, RefreshCwIcon, SquareIcon, TriangleAlertIcon, WorkflowIcon } from '@/components/icons';
import { useMemo, useSyncExternalStore, type ReactNode } from 'react';
import { useAsk } from '@/components/Ask';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import { stopFleet } from '../../core/app/commands.ts';
import type { Host } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import { epicRows, isSameEpic } from '../../core/fleet/epics/rows.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import { fleetStanding } from '../../core/fleet/standing.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { settingsStore } from '../../core/settings/settings.ts';
import { useResource } from '../useResource.ts';
import { PageHeader } from '../shell/PageHeader.tsx';
import { EpicPage } from './epic/EpicPage.tsx';
import { stopQuestion } from './epic-words.ts';
import { FleetHome } from './FleetHome.tsx';
import { homeLine } from './home-words.ts';
import { FleetSetupPage } from './setup/FleetSetupPage.tsx';
import { missingWords } from './setup/setup-words.ts';

const locale = navigator.language;
type Props = { fleet: Fleet; epics: EpicActions; host: Host; where: Navigation; preferences: PreferencesStore };

/** Fleet: its setup while it has none, one of its epics, what it does now, or why it does nothing. */
export function FleetPage({ fleet, epics, host, where, preferences }: Props) {
  const ask = useAsk();
  const settings = useMemo(() => settingsStore(host.connection), [host.connection]);
  const config = useResource(settings.fleet);
  const { value: setup } = useResource(settings.setup);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const link = useSyncExternalStore(fleet.subscribe, fleet.state);
  const { starting, problem: startProblem } = useSyncExternalStore(fleet.starting.subscribe, fleet.starting.state);
  const { value: snapshot, refused } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const { saving, problems } = useSyncExternalStore(epics.changes.subscribe, epics.changes.state);
  const { epic: open } = useSyncExternalStore(where.subscribe, where.state);
  const standing = fleetStanding({ link, snapshot, config, setup });
  const isRunning = link.status === 'connected' && snapshot !== undefined;
  const looked = isRunning && open ? epicRows(snapshot).find((row) => isSameEpic(row, open)) : undefined;
  if (looked && isRunning) return <EpicPage key={`${looked.repo}#${looked.issue}`} {...{ fleet, where, chosen }} config={config.value?.exists ? config.value.config : undefined} row={looked} actions={epics} snapshot={snapshot} />;

  const openSettings = (page: string) => where.show('settings', page);
  const page = (content: ReactNode, subtitle?: string, tools?: ReactNode) => (
    <>
      <PageHeader where={where} title={copy.fleetName(locale)} subtitle={subtitle}>{tools}</PageHeader>
      <div className="min-h-0 flex-1 overflow-y-auto">{content}</div>
    </>
  );
  if (standing.is === 'notSet') return page(<FleetSetupPage host={host} settings={settings} openSettings={openSettings} />);
  if (standing.is === 'invalid') {
    return page(
      <EmptyState className="h-full" icon={<TriangleAlertIcon />} title={copy.fleetInvalidTitle(locale)} line={copy.fleetInvalidDetail(locale, { reason: config.refused!.message })}>
        <Button variant="outline" size="sm" onClick={() => openSettings('behavior')}>{copy.lifecycleOpenSettings(locale)}</Button>
      </EmptyState>,
    );
  }
  if (isRunning) {
    const isChecking = saving.includes('check') || (snapshot.nextCheckAt !== null && snapshot.nextCheckAt <= snapshot.now);
    const said = [problems.check, problems.intake, refused].flatMap((problem) => problem?.message ?? []);
    return page(
      <>
        {said.map((words) => <Problem key={words} className="mx-6 mt-6 w-auto">{words}</Problem>)}
        <FleetHome snapshot={snapshot} chosen={chosen} openEpic={({ repo, issue }) => where.openEpic({ repo, issue })} />
      </>,
      homeLine(snapshot),
      <>
        <Button variant="ghost" size="sm" disabled={isChecking} title={isChecking ? copy.epicsToolbarChecking(locale) : copy.epicsToolbarCheckGithub(locale)} onClick={() => void epics.checkNow()}><RefreshCwIcon className={isChecking ? 'animate-spin motion-reduce:animate-none' : ''} />{copy.epicsToolbarCheckNow(locale)}</Button>
        <Button variant="ghost" size="sm" disabled={saving.includes('intake')} title={snapshot.paused ? copy.epicsToolbarResumeIntake(locale) : copy.epicsToolbarPauseIntake(locale)} onClick={() => void epics.setPaused(snapshot.paused === false)}>{snapshot.paused ? <PlayIcon /> : <PauseIcon />}{snapshot.paused ? copy.lifecycleIntakeResume(locale) : copy.lifecycleIntakePause(locale)}</Button>
        <Button variant="ghost" size="sm" title={copy.epicsToolbarStopCarrier(locale)} onClick={() => void stopFleet(fleet, preferences, async (running) => (await ask(stopQuestion(running))) !== undefined)}><SquareIcon className="text-destructive" />{copy.epicsToolbarStop(locale)}</Button>
      </>,
    );
  }
  if (link.status === 'otherVersion') return page(<EmptyState className="h-full" icon={<TriangleAlertIcon />} title={copy.fleetName(locale)} line={copy.lifecycleVersionsDiffer(locale)} />);
  if (link.status !== 'noService') return page(<EmptyState className="h-full" isLoading title={copy.lifecycleConnecting(locale)} />);
  const [lacks] = standing.is === 'missing' ? standing.what : [];
  return page(
    <EmptyState className="h-full" icon={<PowerIcon />} title={copy.sidebarStopped(locale)} line={copy.lifecycleStoppedHint(locale)}>
      <Button disabled={starting || standing.is !== 'ready'} onClick={() => void fleet.startFleet()}><WorkflowIcon />{starting ? copy.lifecycleStarting(locale) : copy.lifecycleStart(locale)}</Button>
      {startProblem && <Problem>{startProblem.message}</Problem>}
      {lacks && (
        <>
          <p className="text-sm text-amber-600 dark:text-amber-500">{missingWords[lacks]}</p>
          <Button variant="outline" size="sm" onClick={() => openSettings(lacks === 'identity' ? 'identities' : 'watching')}>{copy.lifecycleOpenSettings(locale)}</Button>
        </>
      )}
    </EmptyState>,
  );
}
