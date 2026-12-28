import { GlobeIcon, PlusIcon, ServerIcon } from '@/components/icons';
import { createElement, useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import type { Tone } from '@/components/Dot';
import { Problem } from '@/components/Notice';
import { LinkRow } from '@/components/LinkRow';
import { markOf } from '@/components/marks';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { LOCAL, type Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { HostStatus } from '../../../core/host/host.ts';
import type { SettingsProps } from '../settings-props.ts';
import { HostScreen } from './HostScreen.tsx';

const locale = navigator.language;

const statusWords: Record<HostStatus, string> = {
  connected: copy.serversReachConnected(locale), connecting: copy.serversReachChecking(locale), needsToken: copy.serversReachRefused(locale), denied: copy.serversReachRefused(locale),
  blocked: copy.serversReachBlocked(locale), otherVersion: copy.serversReachOlder(locale), noService: copy.serversReachSessionsDown(locale),
  unreachable: copy.serversReachUnreachable(locale), lost: copy.serversReachUnreachable(locale), unknownHost: copy.serversReachUnreachable(locale),
};
const tones: Partial<Record<HostStatus, Tone>> = { connected: 'good', connecting: 'attention', unreachable: 'bad', lost: 'bad' };
export const toneOf = (status: HostStatus): Tone => tones[status] ?? 'attention';
export const useHostStatus = ({ connection }: Host) => statusWords[useSyncExternalStore(connection.subscribe, connection.state).status];

/** The other machines whose sessions are used here. */
export function HostsPage(props: SettingsProps) {
  const { hosts, inside: [id], open } = props;
  const { hosts: all, problem } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const [isAdding, setAdding] = useState(false);
  const chosen = all.find((host) => host.id === id);
  if (chosen) return <HostScreen key={chosen.id} {...props} host={chosen} />;
  const others = all.filter((host) => host.id !== LOCAL);
  const add = <Button size="sm" variant={others.length === 0 ? 'default' : 'secondary'} className="rounded-full" onClick={() => setAdding(true)}><PlusIcon />{copy.serversAddHost(locale)}</Button>;
  return (
    <>
      {problem && <Problem>{problem.message}</Problem>}
      <RowGroup title={copy.serversGroupHosts(locale)} note={copy.serversFooter(locale)} below={isAdding === false && others.length > 0 && add}>
        {others.map((host) => <HostRow key={host.id} host={host} open={() => open(`hosts/${encodeURIComponent(host.id)}`)} />)}
        {others.length === 0 && <EmptyState icon={<GlobeIcon />} title={copy.serversEmptyTitle(locale)} line={copy.serversEmptyDetail(locale)}>{isAdding || add}</EmptyState>}
      </RowGroup>
      {isAdding && <AddHost hosts={hosts} close={() => setAdding(false)} />}
    </>
  );
}

const HostRow = ({ host, open }: { host: Host; open(): void }) => <LinkRow icon={createElement(markOf(host.record?.icon) ?? ServerIcon)} tone={toneOf(useSyncExternalStore(host.connection.subscribe, host.connection.state).status)} title={host.record?.name} detail={`${useHostStatus(host)} · ${host.record?.url}`} open={open} />;

function AddHost({ hosts, close }: { hosts: SettingsProps['hosts']; close(): void }) {
  const { saving, problems } = useSyncExternalStore(hosts.changes.subscribe, hosts.changes.state);
  const [address, setAddress] = useState('');
  const isBusy = saving.includes('add');
  const add = async (form: FormData) => {
    const [name, token] = [String(form.get('name')).trim(), String(form.get('token'))];
    const added = await hosts.add({ address: address.trim(), token, ...(name !== '' && { name }) });
    if (added !== undefined) close();
  };
  return (
    <form onSubmit={(event) => {
      event.preventDefault();
      void add(new FormData(event.currentTarget));
    }}>
      <RowGroup title={copy.serversAddSheetTitle(locale)} note={copy.serversAddSheetDetail(locale)}>
        <Row htmlFor="host-address" title={copy.serversAddressTitle(locale)} detail={copy.serversAddressDetail(locale)} problem={problems.add?.message}><Input id="host-address" autoFocus className="w-64" placeholder={copy.serversAddressPlaceholder(locale)} value={address} onChange={({ target }) => setAddress(target.value)} /></Row>
        <Row htmlFor="host-name" title={copy.serversNameTitle(locale)} detail={copy.serversNameHelp(locale)}><Input id="host-name" name="name" className="w-64" maxLength={100} placeholder={copy.serversNamePlaceholder(locale)} /></Row>
        <Row htmlFor="host-token" title={copy.serversTokenTitle(locale)} detail={copy.serversTokenDetail(locale)}><Input id="host-token" name="token" type="password" autoComplete="off" className="w-64" placeholder={copy.serversTokenPaste(locale)} /></Row>
        <div className="flex justify-end gap-2 p-3">
          <Button type="button" size="sm" variant="secondary" onClick={close}>{copy.serversCancel(locale)}</Button>
          <Button type="submit" size="sm" disabled={address.trim() === '' || isBusy}>{isBusy ? copy.serversAddChecking(locale) : copy.serversAdd(locale)}</Button>
        </div>
      </RowGroup>
    </form>
  );
}
