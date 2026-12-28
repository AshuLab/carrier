import { useSyncExternalStore } from 'react';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { accountWithFolder } from '../../../core/settings/shared-folder.ts';
import { useResource } from '../../useResource.ts';
import type { SettingsProps } from '../settings-props.ts';

/** Says that another account has a folder too. It is no problem: two can share a sign-in for another model. */
export function useSharedFolder({ settings, hosts }: Pick<SettingsProps, 'settings' | 'hosts'>) {
  const { value } = useResource(settings.accounts);
  const { catalog } = hosts.find(LOCAL)!;
  const { info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  return (account: Parameters<typeof accountWithFolder>[1], folder: string) => {
    const name = accountWithFolder(value?.accounts ?? [], account, folder, info?.home ?? '');
    return name && copy.providersSharedFolder(navigator.language, { name });
  };
}
