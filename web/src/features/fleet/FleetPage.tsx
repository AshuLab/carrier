import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import type { Host } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import { epicActions } from '../../core/fleet/epics/actions.ts';
import { epicGroups } from '../../core/fleet/epics/groups.ts';
import { epicRows, isSameEpic } from '../../core/fleet/epics/rows.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import { canStartFleet, fleetStanding, fleetWork } from '../../core/fleet/standing.ts';
import { settingsStore } from '../../core/settings/settings.ts';
import { useResource } from '../useResource.ts';
import { EpicPage } from './EpicPage.tsx';
import { FleetSetupPage } from './FleetSetupPage.tsx';

// With no design yet: where Fleet stands, its setup, its epics and the one that is open.

export function FleetPage({ fleet, host, where }: { fleet: Fleet; host: Host; where: Navigation }) {
  const settings = useMemo(() => settingsStore(host.connection), [host.connection]);
  const config = useResource(settings.fleet);
  const { value: setup } = useResource(settings.setup);
  const link = useSyncExternalStore(fleet.subscribe, fleet.state);
  const { starting, problem } = useSyncExternalStore(fleet.starting.subscribe, fleet.starting.state);
  const { value: snapshot, refused } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const standing = fleetStanding({ link, snapshot, config, setup });
  const work = fleetWork(link, snapshot);
  return (
    <section>
      <h1>Fleet</h1>
      <p role="status">{starting ? 'starting' : work.is} {work.slots && `${work.slots.busy}/${work.slots.total}`}</p>
      <p>{standing.is} {'what' in standing && standing.what.join(', ')}</p>
      {link.status === 'noService' && <button disabled={starting || canStartFleet(standing) === false} onClick={() => void fleet.startFleet()}>Start Fleet</button>}
      {[problem?.message, refused?.message, snapshot?.problem].map((words) => words && <p role="alert" key={words}>{words}</p>)}
      {standing.is === 'notSet' && <FleetSetupPage host={host} done={() => void settings.fleet.refresh()} />}
      {link.status === 'connected' && snapshot && <Epics fleet={fleet} where={where} snapshot={snapshot} />}
    </section>
  );
}

function Epics({ fleet, where, snapshot }: { fleet: Fleet; where: Navigation; snapshot: Parameters<typeof epicRows>[0] }) {
  const { epic: open } = useSyncExternalStore(where.subscribe, where.state);
  const actions = useMemo(() => epicActions(fleet), [fleet]);
  const { saving, problems } = useSyncExternalStore(actions.changes.subscribe, actions.changes.state);
  useEffect(() => {
    actions.start();
    return actions.stop;
  }, [actions]);
  const [search, setSearch] = useState('');
  const [by, setBy] = useState<'status' | 'repo'>('status');
  const rows = epicRows(snapshot);
  const shown = open && rows.find((row) => isSameEpic(row, open));
  return (
    <>
      <button disabled={saving.includes('check')} onClick={() => void actions.checkNow()}>Check now</button>
      <button disabled={saving.includes('intake')} onClick={() => void actions.setPaused(snapshot.paused === false)}>{snapshot.paused ? 'Take epics' : 'Pause'}</button>
      <input type="search" aria-label="Search epics" value={search} onChange={({ target }) => setSearch(target.value)} />
      <button onClick={() => setBy(by === 'status' ? 'repo' : 'status')}>By {by}</button>
      {[problems.check, problems.intake].map((problem) => problem && <p role="alert" key={problem.message}>{problem.message}</p>)}
      {epicGroups(rows, by, search).map(({ of, title, rows: mine, startsFolded }) => (
        <details key={title ?? of} open={startsFolded === false}>
          <summary>{title ?? of} {mine.length}</summary>
          <ul>
            {mine.map((row) => (
              <li key={`${row.repo}#${row.issue}`}><button onClick={() => where.openEpic({ repo: row.repo, issue: row.issue })}>{row.repo}#{row.issue} {row.title} ({row.state})</button></li>
            ))}
          </ul>
        </details>
      ))}
      {shown && <EpicPage key={`${shown.repo}#${shown.issue}`} fleet={fleet} row={shown} actions={actions} now={snapshot.now} />}
    </>
  );
}
