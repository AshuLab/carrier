import { useMemo, useState, useSyncExternalStore } from 'react';
import { epicName, type EpicActions } from '../../core/fleet/epics/actions.ts';
import { changedFiles } from '../../core/fleet/epics/files.ts';
import { findingsOf } from '../../core/fleet/epics/findings.ts';
import { outputRows } from '../../core/fleet/epics/output.ts';
import { epicFigures, pipeline, type EpicDetail } from '../../core/fleet/epics/pipeline.ts';
import { epicReadings, executionOutput, fileChange } from '../../core/fleet/epics/readings.ts';
import { epicRounds } from '../../core/fleet/epics/rounds.ts';
import { pullRequestUrl, type EpicRow } from '../../core/fleet/epics/rows.ts';
import { epicSessions, type EpicSession } from '../../core/fleet/epics/sessions.ts';
import { epicSlices } from '../../core/fleet/epics/slices.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import type { FleetConfig } from '../../core/settings/roles.ts';
import { resumeWords } from './resume-words.ts';
import { useResource } from '../useResource.ts';

// With no design yet: one epic, with what can be done to it, and what its agents did.

type Props = { fleet: Fleet; config?: FleetConfig; row: EpicRow; actions: EpicActions; now: number };

export function EpicPage({ fleet, config, row, actions, now }: Props) {
  const { repo, issue } = row;
  const readings = useMemo(() => epicReadings(fleet, { repo, issue }), [fleet, repo, issue]);
  const { value: detail, refused: noDetail } = useResource(readings.detail);
  const { value: sessions, refused: noSessions } = useResource(readings.sessions);
  const { value: files, refused: noFiles } = useResource(readings.files);
  const { resuming } = useSyncExternalStore(actions.subscribe, actions.state);
  const { problems } = useSyncExternalStore(actions.changes.subscribe, actions.changes.state);
  const [change, setChange] = useState<{ section: string; path: string }>();
  const name = epicName(row);
  const refusals = new Set([noDetail, noSessions, noFiles, problems[name], problems[`resume ${name}`]].flatMap((problem) => problem?.message ?? []));
  const pr = detail?.pr?.number ?? ('epic' in row && 'prNumber' in row.epic ? row.epic.prNumber : undefined);
  const isOver = row.state === 'done' || row.state === 'cancelled';
  return (
    <article>
      <h2>{row.title ?? name}</h2>
      <ol>{pipeline(row, detail).map(({ step, state }) => <li key={step}>{step}: {state}</li>)}</ol>
      {row.state === 'needsYou' && <p role="alert">{row.epic.needsHumanReason}</p>}
      {row.state === 'needsYou' && actions.can('resumeEpic') && <button disabled={name in resuming} onClick={() => void (confirm(resumeWords(row.epic, navigator.language)) && actions.resume(row))}>{name in resuming ? 'Resuming…' : 'Resume'}</button>}
      {row.state === 'running' && actions.can('recoverEpic') && <button onClick={() => void actions.recover(row)}>Recover</button>}
      {isOver && actions.can('dismissEpic') && <button onClick={() => void actions.dismiss(row)}>Remove from the list</button>}
      {[...refusals].map((words) => <p role="alert" key={words}>{words}</p>)}
      {pr && <a href={pullRequestUrl(repo, pr)} target="_blank" rel="noreferrer">Pull request #{pr}</a>}
      <pre>{JSON.stringify({ figures: epicFigures(row, detail, now), slices: epicSlices(row, detail), rounds: epicRounds(row, detail) }, null, 2)}</pre>
      {sessions && epicSessions(sessions, config).map((one) => <Execution key={one.session.executionId} fleet={fleet} one={one} detail={detail} />)}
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
      <summary>{one.bot ?? session.agent.harness} {session.agent.model} {one.effort} {session.stage} {session.round} ({one.state})</summary>
      {session.failure && <p role="alert">{session.failure.kind} {session.failure.detail}</p>}
      {session.result && <p>{session.result.outcome} {session.result.reason} {session.result.verification && `CI ${session.result.verification.ci}: ${session.result.verification.evidence}`}</p>}
      {open && <Output fleet={fleet} executionId={session.executionId} slices={detail?.slices} />}
      <pre>{JSON.stringify(findingsOf(detail, session.stage, session.round), null, 2)}</pre>
    </details>
  );
}

function Output({ fleet, executionId, slices }: { fleet: Fleet; executionId: string; slices?: EpicDetail['slices'] }) {
  const output = useMemo(() => executionOutput(fleet, executionId), [fleet, executionId]);
  const { events, running, structured, tail, refused } = useResource(output);
  if (refused) return <p role="alert">{refused.message}</p>;
  return <pre>{structured ? JSON.stringify(outputRows(events, { slices, running }), null, 2) : tail.join('\n')}</pre>;
}

function Change({ fleet, row, section, path }: { fleet: Fleet; row: EpicRow; section: string; path: string }) {
  const change = useMemo(() => fileChange(fleet, row, section, path), [fleet, row.repo, row.issue, section, path]);
  const { value, refused } = useResource(change);
  return <pre>{refused?.message ?? value?.note ?? value?.rows.map(({ sign, text }) => `${sign}${text}`).join('\n')}</pre>;
}
