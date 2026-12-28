import { TriangleAlertIcon } from '@/components/icons';
import { useMemo, useSyncExternalStore, type ReactNode } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import type { Host } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import type { EpicAnswers } from '../../core/fleet/epics/answers.ts';
import { epicRows, isSameEpic } from '../../core/fleet/epics/rows.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { PageHeader } from '../shell/PageHeader.tsx';
import { FleetHost } from './accounts.ts';
import { ControlBlock } from './ControlBlock.tsx';
import { EpicPage } from './epic/EpicPage.tsx';
import { FleetHome } from './FleetHome.tsx';
import { homeLine } from './home-words.ts';
import { FleetSetupPage } from './setup/FleetSetupPage.tsx';
import { useFleetControl } from './useFleetControl.ts';
import { Writing } from './writing.ts';

const locale = navigator.language;
type Props = { fleet: Fleet; epics: EpicActions; answers: EpicAnswers; host: Host; where: Navigation; preferences: PreferencesStore; dictation: Dictation; aside: AsideMessages };

/** Fleet: its setup while it has none, one of its epics, or its controls and what it does. */
export function FleetPage({ fleet, epics, answers, host, where, preferences, dictation, aside }: Props) {
  const writing = useMemo(() => ({ dictation, aside, openDictation: () => where.settings.show('dictation') }), [dictation, aside, where]);
  const controls = useFleetControl({ fleet, epics, host, where, preferences });
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { refused } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const { problems } = useSyncExternalStore(epics.changes.subscribe, epics.changes.state);
  const { epic: open, agent } = useSyncExternalStore(where.subscribe, where.state);
  const { shown, config: { value, refused: invalid }, standing, settings } = controls;
  const config = value?.exists ? value.config : undefined;
  const looked = shown && open ? epicRows(shown.snapshot).find((row) => isSameEpic(row, open)) : undefined;
  if (shown && looked) {
    return <FleetHost value={host}><Writing value={writing}><EpicPage key={`${looked.repo}#${looked.issue}`} {...{ fleet, where, chosen, shown, answers, config, agent }} host={host.connection} row={looked} actions={epics} /></Writing></FleetHost>;
  }
  const isRunning = shown?.isOff === false;
  const openSettings = (page: string) => where.settings.show(page);
  const page = (content: ReactNode, subtitle?: string) => (
    <>
      <PageHeader where={where} title={copy.fleetName(locale)} subtitle={subtitle} />
      <div className="flex min-h-0 flex-1 flex-col overflow-y-auto">{content}</div>
    </>
  );
  const kept = isRunning && <div className="p-4.5 pb-0"><ControlBlock {...controls} /></div>; // one that still runs keeps its controls
  if (standing.is === 'notSet') return page(<>{kept}<FleetSetupPage host={host} settings={settings} openSettings={openSettings} /></>);
  if (standing.is === 'invalid') {
    return page(
      <>
        {kept}
        <EmptyState className="flex-1" icon={<TriangleAlertIcon />} title={copy.fleetInvalidTitle(locale)} line={copy.fleetInvalidDetail(locale, { reason: invalid!.message })}>
          <Button variant="outline" size="sm" onClick={() => openSettings('behavior')}>{copy.lifecycleOpenSettings(locale)}</Button>
        </EmptyState>
      </>,
    );
  }
  const said = isRunning ? [problems.check, problems.intake, refused].flatMap((problem) => problem?.message ?? []) : [];
  return page(
    <>
      {said.map((words) => <Problem key={words} className="mx-4.5 mt-4.5 w-auto">{words}</Problem>)}
      <FleetHome controls={controls} actions={epics} answers={answers} chosen={chosen} openEpic={({ repo, issue }) => where.openEpic({ repo, issue })} />
    </>,
    isRunning ? homeLine(shown.snapshot) : config && copy.epicsRepos(locale, { count: config.repos.length }),
  );
}
