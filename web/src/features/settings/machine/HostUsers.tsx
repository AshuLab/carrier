import { useCallback, useEffect, useRef, useState } from 'react';
import { Problem } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { disallow, usersOf, type HostUsers as Users } from '../../../core/app/host-users.ts';
import type { Host, Hosts } from '../../../core/app/hosts.ts';

const locale = navigator.language;
const nameOf = ({ record }: Host) => record?.name ?? copy.serversThisMac(locale);
/** Several hosts in one sentence. */
export const namesOf = (hosts: Host[]) => new Intl.ListFormat(locale).format(hosts.map(nameOf));

/** The hosts whose agents may use this one, each to be removed. It asks them when it comes on screen, and again when one connects or goes. */
export function HostUsers({ hosts, serverId, name }: { hosts: Hosts; serverId: string; name: string }) {
  const [users, setUsers] = useState<Users>();
  const [removing, setRemoving] = useState<string[]>([]);
  const [problem, setProblem] = useState<string>();
  const last = useRef(0);
  const read = useCallback(async () => {
    const mine = ++last.current;
    const now = await usersOf(hosts.state().hosts, serverId);
    if (mine === last.current) setUsers(now); // an older answer can still have one that was removed
  }, [hosts, serverId]);
  useEffect(() => {
    const answering = () => hosts.state().hosts.filter(({ connection }) => connection.state().status === 'connected').map(({ id }) => id).join();
    let before = answering();
    const look = () => {
      const now = answering();
      if (now === before) return; // one that is down is tried every two seconds
      before = now;
      void read();
    };
    const leave = hosts.state().hosts.map(({ connection }) => connection.subscribe(look));
    void read();
    return () => {
      last.current++;
      for (const end of leave) end();
    };
  }, [hosts, read]);
  const remove = async (server: Host) => {
    setRemoving((all) => [...all, server.id]);
    setProblem(undefined);
    try {
      await disallow(server, serverId);
      await read();
    } catch {
      setProblem(copy.hostUsersStillUses(locale, { server: nameOf(server), host: name }));
    } finally {
      setRemoving((all) => all.filter((id) => id !== server.id));
    }
  };
  const all = users?.unasked.length === 0;
  return (
    <>
      <RowGroup title={copy.hostUsersTitle(locale)} note={users && users.unasked.length > 0 && copy.hostUsersUnasked(locale, { servers: namesOf(users.unasked) })}>
        {users === undefined && <Row title={copy.hostUsersAsking(locale)}><Spinner /></Row>}
        {users?.allowed.length === 0 && <Row title={all ? copy.hostUsersNone(locale) : copy.hostUsersNoneAnswered(locale)} detail={all && copy.hostUsersNoneDetail(locale)} />}
        {users?.allowed.map((server) => <Row key={server.id} title={nameOf(server)}><Button size="sm" variant="secondary" disabled={removing.includes(server.id)} aria-label={copy.hostUsersRemoveLabel(locale, { server: nameOf(server) })} onClick={() => void remove(server)}>{copy.serversRemove(locale)}</Button></Row>)}
      </RowGroup>
      {problem && <Problem>{problem}</Problem>}
    </>
  );
}
