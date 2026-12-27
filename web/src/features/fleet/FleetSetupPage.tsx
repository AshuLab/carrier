import { useEffect, useMemo, useSyncExternalStore } from 'react';
import type { Host } from '../../core/app/hosts.ts';
import { canOnlyComment, stillMissing, type SetupRole } from '../../core/fleet/setup/draft.ts';
import { identitiesOf } from '../../core/fleet/setup/facts.ts';
import type { Identity } from '../../core/settings/identities.ts';
import { fleetSetup } from '../../core/fleet/setup/setup.ts';
import { settingsStore } from '../../core/settings/settings.ts';
import { useResource } from '../useResource.ts';

// With no design yet: the first setup of Fleet.

const nameOf = (identity: Identity) => (identity.kind === 'gh' ? 'Your GitHub login' : identity.agent);

export function FleetSetupPage({ host, done }: { host: Host; done(): void }) {
  const { connection, catalog } = host; // the host itself is another object each time the list is read
  const setup = useMemo(() => fleetSetup(settingsStore(connection), catalog), [connection, catalog]);
  const { step, facts, draft, creating, outcome } = useResource(setup);
  const isMade = outcome?.is === 'created' || outcome?.is === 'alreadySetUp';
  useEffect(() => {
    if (isMade) done();
  }, [isMade]);
  if (facts === undefined || draft === undefined) return <p role="status">Reading what this machine has…</p>;
  const roles: SetupRole[] = draft.lead ? ['author', 'reviewer', 'lead'] : ['author', 'reviewer'];
  return (
    <section aria-label="Fleet setup">
      {step === 'who' && (['me', 'bots'] as const).map((mode) => <label key={mode}><input type="radio" name="mode" checked={draft.mode === mode} onChange={() => setup.chooseMode(mode)} />{mode}</label>)}
      {step === 'identities' && roles.map((role) => (
        <label key={role}>{role}
          <select value={nameOf(draft.identities[role])} onChange={({ target }) => setup.change({ identities: { ...draft.identities, [role]: identitiesOf(facts)[target.selectedIndex]! } })}>
            {identitiesOf(facts).map((identity) => <option key={nameOf(identity)}>{nameOf(identity)}</option>)}
          </select>
        </label>
      ))}
      {step === 'accounts' && (
        <>
          <label><input type="checkbox" checked={draft.lead} onChange={({ target }) => setup.change({ lead: target.checked })} />Lead reviewer</label>
          {roles.map((role) => (
            <label key={role}>{role}
              <select value={draft.accounts[role]} onChange={({ target }) => setup.change({ accounts: { ...draft.accounts, [role]: target.value } })}>
                {facts.accounts.map(({ name, displayName }) => <option key={name} value={name}>{displayName ?? name}</option>)}
              </select>
            </label>
          ))}
        </>
      )}
      {step === 'repos' && facts.repos.map((repo) => (
        <label key={repo}>
          <input
            type="checkbox"
            checked={draft.repos.includes(repo)}
            onChange={({ target }) => setup.change({ repos: target.checked ? [...draft.repos, repo] : draft.repos.filter((other) => other !== repo) })}
          />
          {repo}
        </label>
      ))}
      {step === 'summary' && <pre>{JSON.stringify({ ...draft, missing: stillMissing(draft, facts), canOnlyComment: canOnlyComment(draft) }, null, 2)}</pre>}
      {step !== 'who' && <button onClick={setup.back}>Back</button>}
      {step !== 'summary' && <button onClick={setup.next}>Next</button>}
      {step !== 'who' && <button disabled={creating || setup.canFinish() === false} onClick={() => void setup.finish()}>{step === 'summary' ? 'Finish' : 'Skip the rest'}</button>}
      {outcome && outcome.is !== 'created' && <p role="alert">{JSON.stringify(outcome)}</p>}
    </section>
  );
}
