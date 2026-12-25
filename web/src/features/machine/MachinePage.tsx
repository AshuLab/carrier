import { useMemo, useState, useSyncExternalStore } from 'react';
import type { AskMachine } from '../../connection/machine.ts';
import type { HostConnection } from '../../core/host/host.ts';
import { checksStore, toolRows } from '../../core/machine/checks.ts';
import { sharedAddress, sharingStore, tailscaleState, tunnel } from '../../core/machine/sharing.ts';
import { useResource } from '../useResource.ts';

// With no design yet: whether other devices can use this machine, and what it has to work with.

export function MachinePage({ ask, host }: { ask: AskMachine; host: HostConnection }) {
  const sharing = useMemo(() => sharingStore(ask), [ask]);
  const checks = useMemo(() => checksStore(ask, host), [ask, host]);
  const { value, refused } = useResource(sharing);
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const { shown } = useSyncExternalStore(sharing.token.subscribe, sharing.token.state);
  const rows = toolRows(useResource(checks));
  const [open, setOpen] = useState(false);
  const busy = saving.includes('sharing');
  return (
    <section>
      <h1>This machine</h1>
      <h2>Sharing</h2>
      <p role="status">{value === undefined ? 'Looking…' : value.running ? `On, at ${sharedAddress(value)}` : 'Off'}</p>
      {value && <button disabled={busy} onClick={() => void (value.running ? sharing.turnOff() : sharing.turnOn())}>{value.running ? 'Turn off' : 'Turn on'}</button>}
      {[refused, ...Object.values(problems)].map((problem) => problem && <p role="alert" key={problem.message}>{problem.message}</p>)}
      {value?.running && (
        <>
          <button onClick={() => (shown ? sharing.token.hide() : void sharing.token.show())}>{shown ? 'Hide token' : 'Show token'}</button>
          {shown && <pre>{shown.token}{'\n'}{shown.link}</pre>}
          <button onClick={() => setOpen(!open)}>Details</button>
          {open && <pre>{JSON.stringify({ tailscale: tailscaleState(value), tunnel: tunnel(value), devices: value.devices, blocked: value.blocked }, null, 2)}</pre>}
        </>
      )}
      <h2>Programs</h2>
      <button onClick={() => void checks.look()}>Check again</button>
      <ul>
        {rows.map(({ tool, state, version, command }) => (
          <li key={tool}>{tool}: {state} {version} {command && <code>{command}</code>}</li>
        ))}
      </ul>
    </section>
  );
}
