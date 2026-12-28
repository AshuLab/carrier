import { useSyncExternalStore } from 'react';
import { DownloadIcon, RefreshCwIcon, TriangleAlertIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import { updateHelp, updateWords, type Updates } from '../../core/updates/updates.ts';

const locale = navigator.language;

/** An update of the app over the sidebar, from the version that was found to the restart; nothing with none. */
export function UpdatePill({ updates }: { updates: Updates }) {
  const { phase } = useSyncExternalStore(updates.subscribe, updates.state);
  if (phase.is === 'none') return null;
  const { button, isWorking } = updateWords(phase, locale)!;
  const words = phase.is === 'available' ? phase.version : phase.is === 'downloading' ? copy.updatesPillPercent(locale, phase) : phase.is === 'installing' ? copy.updatesRestarting(locale) : button;
  const Icon = phase.is === 'failed' ? TriangleAlertIcon : phase.is === 'ready' ? RefreshCwIcon : DownloadIcon;
  const help = updateHelp(phase, locale);
  return <Button variant="secondary" size="xs" className="rounded-full tabular-nums" aria-label={help} title={help} disabled={phase.is === 'downloading'} onClick={updates.press}>{isWorking ? <Spinner role="presentation" /> : <Icon />}{words}</Button>;
}
