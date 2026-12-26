import { useEffect, useState, useSyncExternalStore } from 'react';
import type { Catalog } from '../../core/host/catalog.ts';
import type { HostConnection } from '../../core/host/host.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import { type NewSessionStore } from '../../core/new-session/new-session.ts';
import { canSend, startOf, written } from '../../core/new-session/state.ts';
import { offersWorktree, startWarning } from '../../core/projects/workspace.ts';
import { pickedFiles } from '../attach.ts';
import { AsideList } from '../message/AsideList.tsx';
import { MessageField } from '../message/MessageField.tsx';
import type { ProjectImages } from '../../core/projects/icon-images.ts';
import { PlacePicker } from './PlacePicker.tsx';

// With no design yet: it shows what the core gives and calls what it offers, to see them work.

type Props = { host: HostConnection; catalog: Catalog; images: ProjectImages; store: NewSessionStore; aside: AsideMessages; sent(session: { sessionId: string; message: string; typedSince: string }): void };

export function NewSessionPage({ host, catalog, images, store, aside, sent }: Props) {
  const state = useSyncExternalStore(store.subscribe, store.state);
  const has = useSyncExternalStore(catalog.subscribe, catalog.state);
  const [problem, setProblem] = useState('');
  useEffect(() => void catalog.refresh(), [catalog]); // the settings may have changed since

  const { place, info } = state;
  const start = startOf(state, has);
  const warning = info && start && startWarning(info, start);
  const problems = [has.offersRefused, state.placeProblem, state.fetchProblem, state.optionsProblem, state.problem].filter((one) => one !== undefined);

  return (
    <section>
      <h1>New session</h1>
      {[problem, ...problems.map((one) => one.message)].filter((words) => words !== '').map((words) => <p role="alert" key={words}>{words}</p>)}
      <PlacePicker host={host} catalog={catalog} images={images} store={store} />
      <p>
        {place === undefined ? 'Nowhere chosen' : place.kind === 'scratch' ? 'Scratch' : place.folder} {place?.kind === 'repo' && place.toClone && '(will be cloned)'}
        {state.placeProblem && <button onClick={() => void store.retryPlace()}>Try again</button>}
      </p>
      {info && info.branches.length > 0 && (
        <fieldset>
          <legend>Branch</legend>
          <select aria-label="Branch" value={state.picked ?? info.branch ?? ''} onChange={(event) => store.chooseBranch(event.target.value)}>
            <option value="" disabled>Choose a branch</option>
            {info.branches.map((branch) => <option key={branch.name}>{branch.name}</option>)}
          </select>
          {place?.kind !== 'repo' || place.toClone === false ? <button disabled={state.fetching} onClick={() => void store.fetchNow()}>Fetch now</button> : null}
          {state.unreachable && <p>origin could not be reached.</p>}
          {info.dirty > 0 && state.worktree === false && <p>{info.dirty} files with changes not committed.</p>}
          <label><input type="checkbox" disabled={offersWorktree(info) === false} checked={state.worktree} onChange={(event) => void store.useWorktree(event.target.checked)} /> New worktree</label>
          {state.worktree && (
            <p>
              carrier/<input aria-label="Worktree name" value={state.name} onChange={(event) => store.setName(event.target.value)} /> <button onClick={() => void store.rollName()}>Another</button> {state.nameState} {state.nameReason}
              {start?.side && (
                <select aria-label="Start from" value={start.side} onChange={(event) => store.chooseBranch(start.branch, event.target.value as 'remote' | 'local')}>
                  <option value="remote">remote</option>
                  <option value="local">local</option>
                </select>
              )}
              {warning && ` ${warning.count} ${warning.kind === 'behind' ? 'behind origin' : 'not pushed'}`}
            </p>
          )}
        </fieldset>
      )}
      <fieldset>
        <legend>Agent</legend>
        <select aria-label="Agent" value={state.agent ?? ''} onChange={(event) => store.chooseAgent(event.target.value)}>
          <option value="" disabled>No agent</option>
          {has.offers?.agents.map((agent) => <option key={agent.name} disabled={agent.found === false}>{agent.name}</option>)}
        </select>
        {state.loadingOptions && ' Loading its options…'}
        {store.options().map((option) => (
          <label key={option.id}>
            {' '}{option.label}{' '}
            <select value={option.current} onChange={(event) => store.chooseOption(option.id, event.target.value)}>
              {option.values.map((value) => <option key={value.id} value={value.id}>{value.label}</option>)}
            </select>
          </label>
        ))}
      </fieldset>
      <form
        onSubmit={(event) => {
          event.preventDefault();
          void store.send().then((session) => session && sent(session));
        }}
      >
        <MessageField label="Message" text={state.text} setText={store.setText} walk={store.walk} />
        <AsideList aside={aside} box={store} empty={written(state) === false} origin="New session" />
        <input
          type="file"
          multiple
          aria-label="Attach files"
          onChange={(event) => store.files.attach(pickedFiles(event))}
        />
        <ul>
          {state.files.map((file) => (
            <li key={file.id}>
              {file.name} {file.copy ? 'ready' : (file.problem?.message ?? `${file.sent} of ${file.size}`)}
              {file.problem && <button type="button" onClick={() => store.files.retry(file.id)}>Try again</button>}
              <button type="button" onClick={() => store.files.remove(file.id)}>Remove</button>
            </li>
          ))}
        </ul>
        <button disabled={canSend(state, has) === false}>{state.sending ? 'Sending…' : 'Send'}</button>
        <button type="button" onClick={() => void store.leave().then(() => setProblem(''), (error: Error) => setProblem(error.message))}>Save for later</button>
      </form>
    </section>
  );
}
