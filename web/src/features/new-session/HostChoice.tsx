import { useSyncExternalStore } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { LOCAL, shownHosts, type Host, type Hosts } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { moveNewSession } from '../../core/new-session/move.ts';

const locale = navigator.language;

/** The machine the session runs on; the message goes with it to the one that is chosen. */
export function HostChoice({ hosts, host, where }: { hosts: Hosts; host: Host; where: Navigation }) {
  const shown = shownHosts(useSyncExternalStore(hosts.subscribe, hosts.state).hosts);
  if (shown.length < 2) return null;
  const choices = shown.map(({ id, record, connection }) => ({ value: id, words: id === LOCAL ? copy.serversThisMac(locale) : (record?.name ?? id), disabled: id !== host.id && connection.state().status !== 'connected' }));
  const choose = (id: string) => {
    const next = hosts.find(id);
    if (next === undefined || id === host.id) return;
    void moveNewSession(host.newSession, next.newSession);
    where.chooseHost(id);
  };
  return <ChoiceSelect label={copy.sessionsFilterHost(locale)} value={host.id} choices={choices} choose={choose} />;
}
