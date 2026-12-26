import { useMemo, useState, useSyncExternalStore } from 'react';
import { epicName, type EpicActions } from '../../core/fleet/epics/actions.ts';
import { changedFiles } from '../../core/fleet/epics/files.ts';
import { findingsOf } from '../../core/fleet/epics/findings.ts';
import { outputRows } from '../../core/fleet/epics/output.ts';
import { epicFigures, pipeline, type EpicDetail } from '../../core/fleet/epics/pipeline.ts';
import { epicReadings, executionOutput, fileChange } from '../../core/fleet/epics/readings.ts';
import { epicRounds } from '../../core/fleet/epics/rounds.ts';
import type { EpicRow } from '../../core/fleet/epics/rows.ts';
import { epicSessions, type EpicSession } from '../../core/fleet/epics/sessions.ts';
import { epicSlices } from '../../core/fleet/epics/slices.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import { useResource } from '../useResource.ts';

// With no design yet: one epic, with what can be done to it, and what its agents did.

export function EpicPage({ fleet, row, actions, now }: { fleet: Fleet; row: EpicRow; actions: EpicActions; now: number }) {
  const { repo, issue } = row;
  const readings = useMemo(() => epicReadings(fleet, { repo, issue }), [fleet, repo, issue]);
  const { value: detail } = useResource(readings.detail);
  const { value: sessions } = useResource(readings.sessions);
  const { value: files } = useResource(readings.files);
  const { resuming } = useSyncExternalStore(actions.subscribe, actions.state);
  const { problems } = useSyncExternalStore(actions.changes.subscribe, actions.changes.state);
  const [change, setChange] = useState<{ section: string; path: string }>();
  const name = epicName(row);
  const isOver = row.state === 'done' || row.state === 'cancelled';
  return (
    <article>
      <h2>{row.title ?? name}</h2>
      <ol>{pipeline(row, detail).map(({ step, state }) => <li key={step}>{step}: {state}</li>)}</ol>
      {row.state === 'needsYou' && <p role="alert">{row.epic.needsHumanReason}</p>}
      {row.state === 'needsYou' && actions.can('resumeEpic') && <button disabled={name in resuming} onClick={() => void actions.resume(row)}>{name in resuming ? 'Resuming…' : 'Resume'}</button>}
      {row.state === 'running' && actions.can('recoverEpic') && <button onClick={() => void actions.recover(row)}>Recover</button>}
      {isOver && actions.can('dismissEpic') && <button onClick={() => void actions.dismiss(row)}>Remove from the list</button>}
      {[problems[name], problems[`resume ${name}`]].map((problem) => problem && <p role="alert" key={problem.message}>{problem.message}</p>)}
      <pre>{JSON.stringify({ figures: epicFigures(row, detail, now), slices: epicSlices(row, detail), rounds: epicRounds(row, detail) }, null, 2)}</pre>
      {sessions && epicSessions(sessions).map((one) => <Execution key={one.session.executionId} fleet={fleet} one={one} detail={detail} />)}
      {files && changedFiles(files).sections.map(({ id, title, files: changed }) => (
        <details key={id}>
          <summary>{title}</summary>
          {changed.map(({ path, added, removed }) => <button key={path} onClick={() => setChange({ section: id, path })}>{path} +{added} −{removed}</button>)}
        </details>
      ))}
      {change && <Change key={`${change.section} ${change.path}`} fleet={fleet} row={row} {...change} />}
    </article>
  );
}

function Execution({ fleet, one, detail }: { fleet: Fleet; one: EpicSession; detail?: EpicDetail }) {
  const [open, setOpen] = useState(one.startsOpen);
  const { session } = one;
  return (
    <details open={open} onToggle={({ currentTarget }) => setOpen(currentTarget.open)}>
      <summary>{one.bot ?? session.agent.harness} {session.stage} {session.round} ({one.state})</summary>
      {open && <Output fleet={fleet} executionId={session.executionId} slices={detail?.slices} />}
      <pre>{JSON.stringify(findingsOf(detail, session.stage, session.round), null, 2)}</pre>
    </details>
  );
}

function Output({ fleet, executionId, slices }: { fleet: Fleet; executionId: string; slices?: EpicDetail['slices'] }) {
  const output = useMemo(() => executionOutput(fleet, executionId), [fleet, executionId]);
  const { events, running, structured, tail } = useResource(output);
  return <pre>{structured ? JSON.stringify(outputRows(events, { slices, running }), null, 2) : tail.join('\n')}</pre>;
}

function Change({ fleet, row, section, path }: { fleet: Fleet; row: EpicRow; section: string; path: string }) {
  const change = useMemo(() => fileChange(fleet, row, section, path), [fleet, row.repo, row.issue, section, path]);
  const { value, refused } = useResource(change);
  return <pre>{refused?.message ?? value?.note ?? value?.rows.map(({ sign, text }) => `${sign}${text}`).join('\n')}</pre>;
}
