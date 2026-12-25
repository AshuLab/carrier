import { useMemo, useState, useSyncExternalStore } from 'react';
import { epicReadings, type Fleet } from '../../core/fleet/fleet.ts';
import { useResource } from '../useResource.ts';

// With no design yet: whether Fleet runs, its epics, and one of them.

export function FleetPage({ fleet }: { fleet: Fleet }) {
  const { status } = useSyncExternalStore(fleet.subscribe, fleet.state);
  const { starting, problem } = useSyncExternalStore(fleet.starting.subscribe, fleet.starting.state);
  const { value, refused } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const [picked, setPicked] = useState<{ repo: string; issue: number }>();
  const running = status === 'connected';
  return (
    <section>
      <h1>Fleet</h1>
      <p role="status">{starting ? 'Starting…' : running ? 'Running' : 'Not running'}</p>
      {status === 'noService' && <button disabled={starting} onClick={() => void fleet.startFleet()}>Start Fleet</button>}
      {[problem?.message, refused?.message].map((words) => words && <p role="alert" key={words}>{words}</p>)}
      {running && value && (
        <>
          <button onClick={() => void fleet.ask('checkNow', {}).then(fleet.readAll)}>Check now</button>
          <ul>
            {value.epics.map(({ repo, issue, title, status: state }) => (
              <li key={`${repo}#${issue}`}><button onClick={() => setPicked({ repo, issue })}>{repo}#{issue} {title} ({state})</button></li>
            ))}
          </ul>
          {picked && <EpicDetail key={`${picked.repo}#${picked.issue}`} fleet={fleet} {...picked} />}
        </>
      )}
    </section>
  );
}

function EpicDetail({ fleet, repo, issue }: { fleet: Fleet; repo: string; issue: number }) {
  const readings = useMemo(() => epicReadings(fleet, { repo, issue }), [fleet, repo, issue]);
  const detail = useResource(readings.detail);
  const sessions = useResource(readings.sessions);
  const files = useResource(readings.files);
  return <pre>{JSON.stringify({ detail, sessions, files }, null, 2)}</pre>;
}
