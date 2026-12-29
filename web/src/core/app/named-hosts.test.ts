import { expect, test, vi } from 'vitest';
import { Refused } from '../../../../src/client/connection/service.ts';
import { removeHost, usersOf } from './host-users.ts';
import { LOCAL, type Host, type HostsState } from './hosts.ts';
import { giveHosts, hostWith, namedHosts, sendNaming, type Said } from './named-hosts.ts';

type Fake = { id: string; serverId?: string; status?: string; takes?: boolean | 'unsaid'; hasToken?: boolean; allowed?: { serverId: string; address: string }[]; down?: boolean };
/** A host as far as naming one needs it; it is one of another client when it is not `local`. */
function fake({ id, serverId = `s-${id}`, status = 'connected', takes = true, hasToken = true, allowed = [], down = false }: Fake) {
  const asked = vi.fn(async (cmd: string, _fields: object) => {
    if (down) throw new Error('down');
    return { hosts: cmd === 'allowedHosts' ? allowed : [] };
  });
  const host = {
    id, ...(id !== LOCAL && { record: { id, name: id, url: `ws://${id}`, hasToken } }),
    connection: { state: () => ({ status }), ask: asked },
    catalog: { state: () => ({ info: { serverId }, ...(takes !== 'unsaid' && { offers: { ...(takes && { allowedHosts: true }) } }) }) },
  } as unknown as Host;
  return { host, asked };
}
const named = (...ids: string[]) => ids.map((id) => ({ kind: 'host' as const, token: `@${id}`, serverId: `s-${id}`, name: id }));
const storeOf = (hosts: Host[], allow = vi.fn(async () => ({}))) => ({ state: (): HostsState => ({ hosts }), allow, remove: vi.fn(async () => ({})) });

test('the hosts to name: none of a host that takes none, neither itself nor this machine, and one that is down only to be seen', () => {
  const all = [fake({ id: LOCAL }), fake({ id: 'linux' }), fake({ id: 'down', status: 'lost', takes: 'unsaid' }), fake({ id: 'old', takes: false }), fake({ id: 'oldDown', takes: false, status: 'lost' }), fake({ id: 'new', takes: 'unsaid' })].map(({ host }) => host);
  expect(namedHosts(all, LOCAL).map(({ name, answers }) => [name, answers])).toEqual([['linux', true], ['down', false]]);
  expect(namedHosts(all, 'linux').map(({ name }) => name)).toEqual(['down']);
  expect(namedHosts(all, 'old')).toEqual([]);
  expect(hostWith(all, 's-linux')?.id).toBe('linux');
  expect(hostWith(all, 's-none')).toBeUndefined();
});

test('the person is asked once for each host that is not allowed, and only a yes gives it', async () => {
  const hosts = [fake({ id: LOCAL }), fake({ id: 'a' }), fake({ id: 'b' })].map(({ host }) => host);
  const allow = vi.fn(async () => ({}));
  const answers: Said[] = ['allow', 'without'];
  const ask = vi.fn(async () => answers.shift()!);
  expect(await giveHosts(storeOf(hosts, allow), LOCAL, named('a', 'b', 'gone'), ask)).toEqual({ go: true, missed: [] });
  expect(ask.mock.calls).toEqual([['a'], ['b']]);
  expect(allow.mock.calls).toEqual([[LOCAL, 'a', 's-a']]);
  expect(await giveHosts(storeOf(hosts, allow), LOCAL, named('a'), async () => 'cancel')).toEqual({ go: false, missed: [] });
  expect(allow).toHaveBeenCalledTimes(1);
});

test('an allowed host is given again without asking, and what fails is told only when it matters', async () => {
  const allowed = [{ serverId: 's-a', address: 'ws://a' }, { serverId: 's-open', address: 'ws://open' }];
  const hosts = [fake({ id: LOCAL, allowed }), fake({ id: 'a' }), fake({ id: 'open', hasToken: false }), fake({ id: 'b' })].map(({ host }) => host);
  const ask = vi.fn(async (): Promise<Said> => 'allow');
  const refusedWith = (code: string) => vi.fn(async () => Promise.reject(new Refused('no', code)));
  const down = refusedWith('host.unreachable');
  expect(await giveHosts(storeOf(hosts, down), LOCAL, named('a', 'open'), ask)).toEqual({ go: true, missed: [] });
  expect(down.mock.calls).toEqual([[LOCAL, 'a', 's-a']]); // one with no token and the same address has nothing new
  expect(ask).not.toHaveBeenCalled();
  expect((await giveHosts(storeOf(hosts, refusedWith('host.token')), LOCAL, named('a'), ask)).missed).toMatchObject([{ host: 'a' }]);
  expect(await giveHosts(storeOf(hosts, down), LOCAL, named('b'), ask)).toMatchObject({ go: true, missed: [{ host: 'b', reason: { code: 'host.unreachable' } }] });
  const unreachable = [fake({ id: LOCAL, down: true }).host, ...hosts.slice(1)];
  expect(await giveHosts(storeOf(unreachable), LOCAL, named('b'), async () => 'cancel')).toEqual({ go: true, missed: [] }); // the send says what is wrong
});

test('who may use a host, and removing it takes the permission from the others and says who kept it', async () => {
  const local = fake({ id: LOCAL, allowed: [{ serverId: 's-a', address: 'ws://a' }] });
  const [a, b, old] = [fake({ id: 'a' }), fake({ id: 'b', down: true }), fake({ id: 'old', takes: false })];
  const hosts = [local, a, b, old].map(({ host }) => host);
  expect(await usersOf(hosts, 's-a')).toEqual({ allowed: [local.host], unasked: [b.host] });
  expect(await (await removeHost(storeOf(hosts), a.host))!.kept).toEqual([b.host]);
  expect(local.asked).toHaveBeenLastCalledWith('removeAllowedHost', { serverId: 's-a' });
  expect([a, old].map(({ asked }) => asked.mock.calls.length)).toEqual([0, 0]);

  const twice = [local.host, a.host, fake({ id: 'again', serverId: 's-a' }).host];
  local.asked.mockClear();
  expect(await (await removeHost(storeOf(twice), a.host))!.kept).toEqual([]);
  expect(local.asked).not.toHaveBeenCalled();
  expect(await removeHost({ ...storeOf(hosts), remove: async () => undefined }, a.host)).toBeUndefined();
});

test('a message that waits for its hosts goes only from the box that still says the same and is on screen', async () => {
  const hosts = [fake({ id: LOCAL }), fake({ id: 'a' })].map(({ host }) => host);
  const run = async (during: (box: { all: string; isHere: boolean }) => void, said: Said = 'allow') => {
    const box = { all: 'run it on @a', isHere: true };
    const [deliver, allow, ask] = [vi.fn(), vi.fn(async () => ({})), vi.fn(async () => (during(box), said))];
    await sendNaming({ hosts: storeOf(hosts, allow), on: LOCAL, read: () => ({ named: named('a'), all: box.all }), ask, isHere: () => box.isHere }, deliver);
    return [deliver, allow].map(({ mock }) => mock.calls.length);
  };
  expect(await run(() => {})).toEqual([1, 1]);
  expect(await run(() => {}, 'without')).toEqual([1, 0]);
  expect(await run(() => {}, 'cancel')).toEqual([0, 0]);
  expect(await run((box) => (box.all = 'something else'))).toEqual([0, 1]);
  expect(await run((box) => (box.isHere = false))).toEqual([0, 0]);

  const ask = vi.fn(async (): Promise<Said> => 'allow');
  await sendNaming({ hosts: storeOf(hosts), on: LOCAL, read: () => ({ named: named('a'), all: '' }), ask, isHere: () => false }, vi.fn());
  expect(ask).not.toHaveBeenCalled(); // it left while the hosts were being tried
});
