import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import type { FleetConfig } from '../../settings/roles.ts';
import { Refused } from '../../../../../src/client/connection/service.ts';
import { canStartFleet, fleetStanding, fleetWork } from '../standing.ts';
import type { Snapshot } from '../epics/rows.ts';
import { canOnlyComment, creationOf, firstDraft, reconciled, stillMissing } from './draft.ts';
import type { Identity } from '../../settings/identities.ts';
import type { SetupFacts } from './facts.ts';

type Case = { name: string; accounts: SetupFacts['accounts']; bots: string[]; login: string | null; expect: Record<string, string> };
const cases = JSON.parse(readFileSync(new URL('../../../../../apple/Tests/Fixtures/fleet-defaults.json', import.meta.url), 'utf8')) as Case[];
const factsOf = ({ accounts, bots, login }: Pick<Case, 'accounts' | 'bots' | 'login'>): SetupFacts => ({ accounts, login: login ?? undefined, repos: ['acme/web'], forge: { installed: true, registry: 'found', agents: bots.map((name) => ({ name })) } as SetupFacts['forge'] });
const said = (identity: Identity) => (identity.kind === 'gh' ? 'gh' : `forge:${identity.agent}`);

test.each(cases)('the setup starts as the Mac and the host do: $name', (one) => {
  const { accounts, identities } = firstDraft(factsOf(one));
  expect({
    authorProvider: accounts.author, reviewerProvider: accounts.reviewer, leadProvider: accounts.lead,
    authorIdentity: said(identities.author), reviewerIdentity: said(identities.reviewer), leadIdentity: said(identities.lead),
  }).toEqual(one.expect);
});

test('what is gone from the machine gives way, and a role with no account that is ready stops the file', () => {
  const before = factsOf({ accounts: [{ name: 'a', harness: 'claude' }, { name: 'b', harness: 'codex' }] as SetupFacts['accounts'], bots: ['one', 'two'], login: null });
  const draft = { ...firstDraft(before), lead: true, repos: ['acme/web'] };
  expect(stillMissing(draft, before)).toEqual([]);
  expect(creationOf(draft, before)).toMatchObject({ author: { provider: 'a', identity: { agent: 'one' } }, reviewer: { provider: 'b' }, leadReviewer: { provider: 'a' }, repos: ['acme/web'] });
  const now = { ...before, accounts: [before.accounts[0]!], repos: [], forge: { ...before.forge, agents: [{ name: 'one' }] } } as SetupFacts;
  const after = reconciled(draft, now);
  expect(after).toMatchObject({ accounts: { author: 'a', reviewer: 'a' }, identities: { author: { agent: 'one' }, reviewer: { kind: 'gh' } }, repos: [] });
  expect(stillMissing(after, now)).toEqual(['identity', 'repos']);
  expect(canOnlyComment({ ...after, mode: 'me', identities: { author: { kind: 'gh' }, reviewer: { kind: 'gh' }, lead: { kind: 'gh' } } })).toEqual(['reviewer', 'lead']);
  expect(creationOf(after, { ...now, accounts: [] })).toBeUndefined();
});

test('Fleet starts only when it is stopped and has what it needs', () => {
  const config = (repos: string[]) => ({ value: { exists: true as const, rev: '1', config: { repos: repos.map((name) => ({ name })), profiles: { gh: { kind: 'gh' } }, agents: { author: { profile: 'gh' }, reviewer: { profile: 'gh' } } } as unknown as FleetConfig } });
  const setup = { login: 'diego', forge: { installed: false, registry: 'none', agents: [] } } as unknown as Parameters<typeof fleetStanding>[0]['setup'];
  const stopped = { status: 'noService' as const, answers: [] };
  const ready = fleetStanding({ link: stopped, config: config(['acme/web']), setup });
  expect(ready).toEqual({ is: 'ready' });
  expect(canStartFleet(ready)).toBe(true);
  expect(fleetStanding({ link: stopped, config: config([]), setup: { ...setup!, login: undefined } })).toEqual({ is: 'missing', what: ['identity', 'repos'] });
  expect(fleetStanding({ link: stopped, config: {} })).toEqual({ is: 'unknown' });
  expect(fleetStanding({ link: stopped, config: { ...config(['acme/web']), refused: new Refused('no', 'config.problem') } })).toEqual({ is: 'invalid' });

  const snapshot = { problem: null, paused: false, slots: { busy: 0, total: 3 } } as Snapshot;
  expect(fleetWork(stopped, snapshot)).toEqual({ is: 'stopped', slots: { busy: 0, total: 3 } });
  const running = { status: 'connected' as const, answers: [] };
  expect([snapshot, { ...snapshot, paused: true }, { ...snapshot, slots: { busy: 1, total: 3 } }, { ...snapshot, paused: true, problem: 'x' }].map((one) => fleetWork(running, one as Snapshot).is)).toEqual(['idle', 'paused', 'running', 'problem']);
});
