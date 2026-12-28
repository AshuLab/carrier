import { useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { useProblem } from '../fleet/FleetSettings.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { harnesses, type Harness } from './account-words.ts';
import { useSharedFolder } from './useSharedFolder.ts';

const locale = navigator.language;

/** The form that adds an account to a provider. */
export function AddAccountScreen({ settings, hosts, open, harness }: Pick<SettingsProps, 'settings' | 'hosts' | 'open'> & { harness: Harness }) {
  const problem = useProblem(settings);
  const [name, setName] = useState('');
  const [folder, setFolder] = useState('');
  const shared = useSharedFolder({ settings, hosts })({ harness }, folder);
  const isRight = /^[a-z][a-z\d-]{0,39}$/.test(name);
  const { name: tool, variable } = harnesses[harness];
  useScreenTitle(copy.providersAddAccount(locale), tool);
  const close = () => open(`providers/${harness}`);
  const add = async () => {
    const configDir = folder.trim();
    if ((await settings.change('add', 'addAccount', { account: { name, harness, ...(configDir !== '' && { configDir }) } })) !== undefined) close();
  };
  return (
    <form onSubmit={(event) => {
      event.preventDefault();
      void add();
    }}>
      <RowGroup>
        <Row htmlFor="account-name" title={copy.providersAddName(locale)} detail={copy.providersAddNameDetail(locale)} problem={name !== '' && !isRight ? copy.providersNameProblem(locale) : problem('add')}><Input id="account-name" autoFocus className="w-56" placeholder={copy.providersAddNamePlaceholder(locale, { harness })} value={name} onChange={({ target }) => setName(target.value)} /></Row>
        {variable && <Row htmlFor="account-folder" title={copy.providersConfigFolder(locale)} detail={<>{copy.providersAddFolderDetail(locale, { variable })}{shared && <><br />{shared}</>}</>}><Input id="account-folder" className="w-56" value={folder} onChange={({ target }) => setFolder(target.value)} placeholder={copy.providersConfigFolderPlaceholder(locale, { harness })} /></Row>}
        <div className="flex justify-end gap-2 p-3"><Button type="button" size="sm" variant="secondary" onClick={close}>{copy.providersCancel(locale)}</Button><Button type="submit" size="sm" disabled={!isRight}>{copy.providersAdd(locale)}</Button></div>
      </RowGroup>
    </form>
  );
}
