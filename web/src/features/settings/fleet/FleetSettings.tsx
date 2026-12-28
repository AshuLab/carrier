import { WorkflowIcon } from '@/components/icons';
import { useSyncExternalStore, type ReactNode } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import { useResource } from '../../useResource.ts';
import type { SettingsProps } from '../settings-props.ts';
import { SignerPictures, useSignerPictures } from './signer-pictures.ts';

const locale = navigator.language;

/** Shows a page of Fleet once its settings are read, or why there are none; over it, what Fleet did with the last change. */
export function FleetSettings({ settings, where, ask, children }: Pick<SettingsProps, 'settings' | 'where' | 'ask'> & { children(config: FleetConfig): ReactNode }) {
  const { value, refused } = useResource(settings.fleet);
  const { fleet } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const pictures = useSignerPictures({ settings, ask });
  if (refused) return <Problem title={copy.fleetInvalidTitle(locale)}>{refused.message}</Problem>;
  if (value === undefined) return <EmptyState isLoading title={copy.chatLoading(locale)} />;
  if (value.exists === false) {
    return (
      <EmptyState icon={<WorkflowIcon />} title={copy.fleetNotSetUpTitle(locale)} line={copy.fleetNotSetUpDetail(locale)}><Button size="sm" onClick={() => where.show('fleet')}>{copy.fleetNotSetUpAction(locale)}</Button></EmptyState>
    );
  }
  return (
    <SignerPictures value={pictures}>
      {fleet?.engine === 'refused' && <Problem title={copy.watchingRefusalTitle(locale)}>{copy.watchingRefusalConsequence(locale)}{'\n'}{copy.watchingRawLabel(locale)}: {fleet.reason.error}</Problem>}
      {fleet?.engine === 'notRunning' && <p role="status" className="text-xs text-muted-foreground">{copy.engineReloadStopped(locale)}</p>}
      {children(value.config)}
    </SignerPictures>
  );
}

/** Why the change of a row was not saved. */
export function useProblem(settings: SettingsProps['settings']) {
  const { problems } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  return (key: string) => problems[key]?.message;
}
