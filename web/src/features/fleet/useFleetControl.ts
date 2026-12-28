import { useMemo, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { toast } from '@/components/ui/toast';
import { stopFleet } from '../../core/app/commands.ts';
import type { Host } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import { canStartFleet, fleetStanding, fleetWork } from '../../core/fleet/standing.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { settingsStore } from '../../core/settings/settings.ts';
import { useResource } from '../useResource.ts';
import { fleetControl, type FleetButton } from './control-words.ts';
import { missingWords } from './setup/setup-words.ts';
import { askToStop } from './stop-words.ts';

const locale = navigator.language;
type Parts = { fleet: Fleet; epics: EpicActions; host: Host; where: Navigation; preferences: PreferencesStore };

/** How Fleet stands and what its buttons do, the same on its page and in the sidebar. */
export function useFleetControl({ fleet, epics, host, where, preferences }: Parts) {
  const ask = useAsk();
  const settings = useMemo(() => settingsStore(host.connection), [host.connection]);
  const config = useResource(settings.fleet);
  const { value: setup } = useResource(settings.setup);
  const link = useSyncExternalStore(fleet.subscribe, fleet.state);
  const { starting, problem } = useSyncExternalStore(fleet.starting.subscribe, fleet.starting.state);
  const { value: snapshot } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const { saving } = useSyncExternalStore(epics.changes.subscribe, epics.changes.state);
  const shown = fleet.shown();
  const standing = fleetStanding({ link, snapshot, config, setup });
  const [lacks] = standing.is === 'missing' ? standing.what : [];
  const work = fleetWork(link, snapshot ?? shown?.snapshot);
  const control = fleetControl({ work: work.is, shown, isStarting: starting, failure: problem?.message, isReady: lacks === undefined, missing: lacks && missingWords[lacks], isOtherVersion: link.status === 'otherVersion' });
  const live = shown?.isOff === false ? shown.snapshot : undefined;
  const isOff: Partial<Record<FleetButton, boolean>> = {
    start: canStartFleet(standing) === false, retry: canStartFleet(standing) === false, pause: saving.includes('intake'), resume: saving.includes('intake'),
    checkNow: saving.includes('check') || (live !== undefined && live.nextCheckAt !== null && live.nextCheckAt <= live.now),
  };
  const press = (button: FleetButton) => {
    switch (button) {
      case 'checkNow': return void epics.checkNow();
      case 'pause': return void epics.setPaused(true);
      case 'resume': return void epics.setPaused(false);
      case 'stop': case 'stopNow': return void stopFleet(fleet, preferences, (what) => askToStop(ask, what));
      case 'keepRunning': return void fleet.keepRunning().catch(() => toast.add({ type: 'error', title: copy.stopKeepFailedTitle(locale), description: copy.stopKeepNoAnswer(locale) }));
      case 'start': case 'retry': return void fleet.startFleet();
      case 'settings': return where.settings.show(lacks === 'identity' ? 'identities' : 'watching');
    }
  };
  return { settings, config, standing, shown, work, control, failure: problem?.message, isDisabled: (button: FleetButton) => isOff[button] === true, press };
}
export type FleetControls = ReturnType<typeof useFleetControl>;
