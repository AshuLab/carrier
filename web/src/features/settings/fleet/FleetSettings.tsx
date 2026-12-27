import { useSyncExternalStore, type ReactNode } from 'react';
import { Alert, AlertAction, AlertDescription, AlertTitle } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import { useResource } from '../../useResource.ts';
import type { SettingsProps } from '../settings-props.ts';

const locale = navigator.language;

/** Shows a page of Fleet once its settings are read, or why there are none; over it, what Fleet did with the last change. */
export function FleetSettings({ settings, where, children }: Pick<SettingsProps, 'settings' | 'where'> & { children(config: FleetConfig): ReactNode }) {
  const { value, refused } = useResource(settings.fleet);
  const { fleet } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  if (refused) return <Alert variant="destructive"><AlertTitle>{copy.fleetInvalidTitle(locale)}</AlertTitle><AlertDescription>{refused.message}</AlertDescription></Alert>;
  if (value === undefined) return <Spinner />;
  if (value.exists === false) {
    return (
      <Alert>
        <AlertTitle>{copy.fleetNotSetUpTitle(locale)}</AlertTitle>
        <AlertDescription>{copy.fleetNotSetUpDetail(locale)}</AlertDescription>
        <AlertAction><Button size="sm" onClick={() => where.show('fleet')}>{copy.fleetNotSetUpAction(locale)}</Button></AlertAction>
      </Alert>
    );
  }
  return (
    <>
      {fleet?.engine === 'refused' && <Alert variant="destructive"><AlertDescription>{copy.engineReloadRefused(locale, { reason: fleet.reason.error })}</AlertDescription></Alert>}
      {fleet?.engine === 'notRunning' && <p role="status" className="text-xs text-muted-foreground">{copy.engineReloadStopped(locale)}</p>}
      {children(value.config)}
    </>
  );
}

/** Why the change of a row was not saved. */
export function useProblem(settings: SettingsProps['settings']) {
  const { problems } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  return (key: string) => problems[key]?.message;
}
