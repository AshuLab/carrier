import { createElement, useId, useSyncExternalStore } from 'react';
import { Problem } from '@/components/Notice';
import { useAsk } from '@/components/Ask';
import { ServerIcon } from '@/components/icons';
import { markOf } from '@/components/marks';
import { MarkPicker } from '@/components/MarkPicker';
import { iconMark } from '@/components/mark-choices';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { toast } from '@/components/ui/toast';
import { Switch } from '@/components/ui/switch';
import { removeHost } from '../../../core/app/host-users.ts';
import { serverIdOf } from '../../../core/app/named-hosts.ts';
import { chosenHosts, setHostChoice, type HostChoice } from '../../../core/app/host-choices.ts';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { usePreferences } from '../preference-rows.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { HostUsers, namesOf } from './HostUsers.tsx';
import { hostIcons } from './host-icons.ts';
import { toneOf, useHostStatus } from './HostsPage.tsx';

const locale = navigator.language;

/** One of the other machines: how it goes, how it is reached and how the lists treat it. */
export function HostScreen({ host, hosts, preferences, open }: SettingsProps & { host: Host }) {
  const { status } = useSyncExternalStore(host.connection.subscribe, host.connection.state);
  const says = useHostStatus(host);
  const { saving, problems } = useSyncExternalStore(hosts.changes.subscribe, hosts.changes.state);
  const ask = useAsk();
  const { id, record } = host;
  useScreenTitle(record?.name, says);
  useSyncExternalStore(host.catalog.subscribe, host.catalog.state); // where a host says its id
  if (record === undefined) return null;
  const serverId = serverIdOf(host);
  const help = { unreachable: copy.serversHelpUnreachable(locale), needsToken: copy.serversHelpRefused(locale), denied: copy.serversHelpRefused(locale), blocked: copy.serversHelpBlocked(locale), otherVersion: copy.serversHelpOlder(locale), noService: copy.serversHelpSessionsDown(locale) }[status as string];
  const same = host.sameAs === undefined ? undefined : hosts.find(host.sameAs);
  const remove = async () => {
    const said = await ask({ title: copy.serversRemoveConfirm(locale, { server: record.name }), action: copy.serversRemove(locale), destructive: true });
    const removed = said === undefined ? undefined : await removeHost(hosts, host);
    if (removed === undefined) return;
    open('hosts');
    const kept = await removed.kept;
    if (kept.length > 0) toast.add({ type: 'warning', timeout: 0, title: copy.hostUsersKeptTitle(locale, { host: record.name }), description: copy.hostUsersKept(locale, { count: kept.length, servers: namesOf(kept), host: record.name }) });
  };
  return (
    <>
      <RowGroup>
        <Row icon={createElement(markOf(record.icon) ?? ServerIcon)} tone={toneOf(status)} title={record.name} detail={help ? `${says}. ${help}` : says} />
        {host.sameAs !== undefined && <Row title={copy.serversSameServerAs(locale, { server: same?.record?.name ?? copy.serversThisMac(locale) })} />}
      </RowGroup>
      {problems[id] && <Problem>{problems[id].message}</Problem>}
      <RowGroup title={copy.serversHostDetails(locale)}>
        <Row title={copy.serversNameTitle(locale)} detail={copy.serversNameHelp(locale)}><SaveField label={copy.serversNameTitle(locale)} className="w-64" maxLength={100} value={record.name} save={(name) => void hosts.edit(id, { name })} /></Row>
        <Row title={copy.serversAddressTitle(locale)} detail={copy.serversAddressDetail(locale)}><SaveField label={copy.serversAddressTitle(locale)} className="w-64" value={record.url} save={(address) => void hosts.edit(id, { address })} /></Row>
        <TokenRow key={String(record.hasToken)} hasToken={record.hasToken} isNeeded={status === 'needsToken'} isSaving={saving.includes(id)} save={(token) => hosts.edit(id, { token })} />
        <Row title={copy.serversIconTitle(locale)}><MarkPicker label={copy.serversIconTitle(locale)} shown={iconMark(record.icon ?? 'server')} value={(record.icon ?? 'server') as string} choices={hostIcons.map(([value, words]) => ({ value: value as string, words, mark: iconMark(value) }))} choose={(icon) => void hosts.edit(id, { icon: icon as typeof record.icon })} /></Row>
      </RowGroup>
      {serverId !== undefined && <HostUsers key={serverId} {...{ hosts, serverId }} name={record.name} />}
      <RowGroup>
        <Choice {...{ hosts, preferences, id }} name="notify.mutedHosts" isOpposite title={copy.serversNotifyTitle(locale)} detail={copy.serversNotifyDetail(locale)} />
        <Choice {...{ hosts, preferences, id }} name="sidebar.hiddenHosts" title={copy.hostHide(locale)} />
        <Row title={copy.serversRemoveButton(locale)}><Button size="sm" variant="destructive" disabled={saving.includes(id)} onClick={() => void remove()}>{copy.serversRemove(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}

function Choice({ hosts, preferences, id, name, title, detail, isOpposite = false }: Pick<SettingsProps, 'hosts' | 'preferences'> & { id: string; name: HostChoice; title: string; detail?: string; isOpposite?: boolean }) {
  const input = useId();
  const isIn = chosenHosts(usePreferences(preferences)[name]).includes(id);
  return <Row htmlFor={input} title={title} detail={detail}><Switch id={input} checked={isIn !== isOpposite} onCheckedChange={(on) => setHostChoice(preferences, name, hosts.state().hosts, id, on !== isOpposite)} /></Row>;
}

/** The token is written and never read back. */
function TokenRow({ hasToken, isNeeded, isSaving, save }: { hasToken: boolean; isNeeded: boolean; isSaving: boolean; save(token: string): Promise<unknown> }) {
  const input = useId();
  return (
    <Row htmlFor={input} title={copy.serversTokenTitle(locale)} detail={isNeeded ? copy.serversTokenNeeded(locale) : hasToken ? copy.serversTokenReplace(locale) : copy.serversTokenDetail(locale)}>
      <form className="flex gap-2" onSubmit={(event) => {
        event.preventDefault();
        const form = event.currentTarget;
        const token = String(new FormData(form).get('token'));
        if (token !== '') void save(token).then((saved) => saved !== undefined && form.reset());
      }}>
        <Input id={input} name="token" type="password" autoComplete="off" className="w-48" placeholder={hasToken ? '••••••••' : copy.serversTokenPaste(locale)} />
        <Button type="submit" size="sm" variant="secondary" disabled={isSaving}>{copy.serversSave(locale)}</Button>
      </form>
    </Row>
  );
}
