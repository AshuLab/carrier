import { useState, useSyncExternalStore } from 'react';
import { LOCAL, type Host, type Hosts } from '../../core/host/hosts.ts';

// With no design yet: the machines this client uses, the one that is looked at, and adding another.

export function HostsPage({ hosts, chosen, choose }: { hosts: Hosts; chosen: string; choose(hostId: string): void }) {
  const { hosts: all, problem } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const { saving, problems } = useSyncExternalStore(hosts.changes.subscribe, hosts.changes.state);
  const [address, setAddress] = useState('');
  const [token, setToken] = useState('');
  return (
    <section>
      <h1>Hosts</h1>
      <ul>
        {all.map((host) => (
          <HostRow key={host.id} host={host} chosen={host.id === chosen} choose={() => choose(host.id)} remove={() => void hosts.remove(host.id)} />
        ))}
      </ul>
      <form
        onSubmit={(event) => {
          event.preventDefault();
          void hosts.add({ address, token }).then((added) => {
            setToken('');
            if (added !== undefined) setAddress('');
          });
        }}
      >
        <input aria-label="Address" value={address} onChange={(event) => setAddress(event.target.value)} />
        <input aria-label="Token" type="password" autoComplete="off" value={token} onChange={(event) => setToken(event.target.value)} />
        <button disabled={address.trim() === '' || saving.includes('add')}>Add host</button>
      </form>
      {[problem, ...Object.values(problems)].map((one) => one && <p role="alert" key={one.message}>{one.message}</p>)}
    </section>
  );
}

function HostRow({ host, chosen, choose, remove }: { host: Host; chosen: boolean; choose(): void; remove(): void }) {
  const { status } = useSyncExternalStore(host.connection.subscribe, host.connection.state);
  return (
    <li>
      <button aria-pressed={chosen} onClick={choose}>{host.record?.name ?? 'This machine'}</button> {status} {host.sameAs && '(the same server as another one)'}{' '}
      {host.id !== LOCAL && <button onClick={remove}>Remove</button>}
    </li>
  );
}
