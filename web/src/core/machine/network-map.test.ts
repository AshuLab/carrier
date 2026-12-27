import { expect, test } from 'vitest';
import { incomingOf, mapLayout, networkMap, outgoingOf, type BlockedDevice, type Device, type MapHost } from './network-map.ts';

const device = (id: string, over: Partial<Device> = {}): Device => ({ id, name: id, dnsName: `${id}.tail.ts.net`, address: '100.64.0.9', os: null, token: false, connectedAt: 5, lastSeenAt: 5, ...over });
const kept = (name: string): BlockedDevice => ({ id: name, name, address: null, blockedAt: 1 });
const host = (id: string, over: Partial<MapHost> = {}): MapHost => ({ id, name: id, url: `ws://${id}.tail.ts.net:47770`, isDown: false, working: 0, needsYou: 0, ...over });
const ids = (machines: { id: string }[]) => machines.map(({ id }) => id);

test('a machine is drawn once: who comes at the left, what is used at the right, both under it, and what needs the person first', () => {
  const map = networkMap({ devices: [device('phone', { connectedAt: null }), device('ipad'), device('mini')], blocked: [kept('old')] }, [host('studio'), host('mini'), host('dead', { isDown: true })]);
  expect([ids(map.left), ids(map.right), ids(map.bottom)]).toEqual([['old', 'ipad', 'phone'], ['dead', 'studio'], ['mini']]);
  expect(map.left.map(incomingOf)).toEqual(['blocked', 'incoming', 'seen']);
  expect([...map.right, ...map.bottom].map(outgoingOf)).toEqual(['down', 'outgoing', 'outgoing']);
  const { lines, center, height, boxes } = mapLayout(map, 700);
  expect(lines.map(({ machine, link }) => `${machine} ${link}`)).toEqual(['old blocked', 'ipad incoming', 'phone seen', 'dead down', 'studio outgoing', 'mini incoming', 'mini outgoing']);
  // who comes ends at this machine, and what it uses begins there
  expect(lines.find(({ machine }) => machine === 'ipad')!.to.x).toBe(center.x - 5);
  expect(lines.find(({ machine }) => machine === 'studio')!.from.x).toBe(center.x + center.width + 5);
  expect([...boxes.values()].every((box) => box.x >= 0 && box.x + box.width <= 700 && box.y + box.height <= height)).toBe(true);
});

test('a long column says how many are left out, and who comes through a tunnel is no machine of the list', () => {
  const map = networkMap({ devices: Array.from({ length: 10 }, (_, at) => device(`d${at}`)), blocked: null }, []);
  expect([map.left.length, map.moreLeft, mapLayout(map, 600).isCompact]).toEqual([7, 3, true]);
  expect(mapLayout(map, 600).moreLeft).toBeDefined();
  expect(networkMap({ devices: [device('tunnel', { address: '127.0.0.1', dnsName: null })], blocked: null }, [host('here', { url: 'ws://127.0.0.1:47771' })]).bottom).toEqual([]);
});
