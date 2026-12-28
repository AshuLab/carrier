import type { Sharing } from '../../../../src/client/connection/protocol.ts';

// Who uses this machine and what it uses, where each is drawn and which way its lines go, as in the Mac app (docs/macos/settings-server.md).
// It says only what this machine knows: never what the others do among themselves.

export type Device = Sharing['devices'][number];
export type BlockedDevice = NonNullable<Sharing['blocked']>[number];
/** One of the other machines this one uses. */
export type MapHost = { id: string; name: string; url: string; isDown: boolean; working: number; needsYou: number };
/** A line goes from who connects to who accepts: now, or it does not get through, or it was here lately, or it is kept out. */
export type MapLink = 'incoming' | 'outgoing' | 'down' | 'seen' | 'blocked';
/** A machine, once, whatever it does with this one. */
export type Machine = { id: string; device?: Device; blocked?: BlockedDevice; host?: MapHost };

/** Everyone who comes in through a tunnel, who has no address of their own and so cannot be blocked one by one. */
export const isTunnel = ({ address }: Device) => address === null || address === '::1' || address.startsWith('127.');
export const incomingOf = ({ device, blocked }: Machine): MapLink | undefined => (blocked ? 'blocked' : device && (device.connectedAt === null ? 'seen' : 'incoming'));
export const outgoingOf = ({ host }: Machine): MapLink | undefined => host && (host.isDown ? 'down' : 'outgoing');
export const flows = (link: MapLink) => link === 'incoming' || link === 'outgoing';
/** Something in it waits for the person or does not work. */
export const needsAttention = ({ blocked, host }: Machine) => blocked !== undefined || (host !== undefined && (host.isDown || host.needsYou > 0));

/** What a column holds: past it, "+N more". */
const COLUMN_ROOM = 8;
/** How many that go both ways fit under this machine; more than these stay in the right column. */
const BOTTOM_ROOM = 3;
export type NetworkMap = { left: Machine[]; right: Machine[]; bottom: Machine[]; moreLeft: number; moreRight: number };

/** Who uses this machine at the left, what it uses at the right, and the ones that do both under it. */
export function networkMap({ devices, blocked }: Pick<Sharing, 'devices' | 'blocked'>, hosts: MapHost[]): NetworkMap {
  const clients = devices.toSorted((one, other) => (other.connectedAt ?? 0) - (one.connectedAt ?? 0) || other.lastSeenAt - one.lastSeenAt);
  const kept = [...(blocked ?? [])];
  const take = <One>(list: One[], is: (one: One) => boolean): One | undefined => {
    const at = list.findIndex(is);
    return at < 0 ? undefined : list.splice(at, 1)[0];
  };
  const known = hosts.map((host): Machine => {
    const address = new URL(host.url).hostname.toLowerCase();
    return {
      id: host.id, host,
      device: take(clients, (device) => isTunnel(device) === false && (address === device.dnsName?.toLowerCase() || address === device.address)),
      // a blocked one keeps no name of Tailscale, only the machine's own, which is how that one begins
      blocked: take(kept, (device) => address === device.address || (address.endsWith('.ts.net') && address.split('.')[0] === device.name.toLowerCase())),
    };
  });
  const servers = [...known.filter(needsAttention), ...known.filter((machine) => needsAttention(machine) === false)];
  const both = servers.filter((machine) => incomingOf(machine) !== undefined);
  const bottom = both.length > BOTTOM_ROOM ? [] : both;
  const [left, moreLeft] = fit([...kept.map((one): Machine => ({ id: one.id, blocked: one })), ...clients.map((device): Machine => ({ id: device.id, device }))]);
  const [right, moreRight] = fit(servers.filter((machine) => bottom.includes(machine) === false));
  return { left, right, bottom, moreLeft, moreRight };
}
const fit = (machines: Machine[]): [Machine[], number] => (machines.length > COLUMN_ROOM ? [machines.slice(0, COLUMN_ROOM - 1), machines.length - COLUMN_ROOM + 1] : [machines, 0]);

type Point = { x: number; y: number };
export type Box = Point & { width: number; height: number };
export type MapLine = { machine: string; link: MapLink; from: Point; to: Point; /** For `d` of a path. */ path: string };
export type MapLayout = { height: number; isCompact: boolean; center: Box; boxes: Map<string, Box>; moreLeft?: Box; moreRight?: Box; lines: MapLine[]; leftColumn: Box; rightColumn: Box };

/** The least a map can be drawn in. */
export const MAP_WIDTH = 510;
const CENTER = { width: 150, height: 92 };
/** Over the columns, for their titles. */
const TOP = 26;
const GAP = 5;

export function mapLayout(map: NetworkMap, width: number): MapLayout {
  const [leftCount, rightCount] = [map.left.length + Number(map.moreLeft > 0), map.right.length + Number(map.moreRight > 0)];
  const isCompact = Math.max(leftCount, rightCount) > 5;
  const [step, tall] = isCompact ? [44, 36] : [68, 52];
  const wide = Math.min(210, Math.max(120, (width - CENTER.width - 120) / 2));
  const columns = Math.max(Math.max(leftCount, rightCount) * step, 212);
  const middle = TOP + columns / 2;
  const center = { x: (width - CENTER.width) / 2, y: middle - CENTER.height / 2, ...CENTER };
  const [leftColumn, rightColumn] = [{ x: 0, y: TOP, width: wide, height: columns }, { x: width - wide, y: TOP, width: wide, height: columns }];
  const boxAt = (at: number, count: number, { x }: Box): Box => ({ x, y: middle - (count * step) / 2 + at * step + (step - tall) / 2, width: wide, height: tall });
  /** Where the lines of a column meet this machine: side by side, never past its edge. */
  const dock = (at: number, count: number) => middle + (at - (count - 1) / 2) * Math.min(12, 60 / count);

  const boxes = new Map<string, Box>();
  const lines: MapLine[] = [];
  const line = (machine: Machine, link: MapLink | undefined, from: Point, to: Point, down = false) => {
    if (link === undefined) return;
    const [x, y] = [(from.x + to.x) / 2, (from.y + to.y) / 2];
    const bends = down ? `${from.x} ${y} ${to.x} ${y}` : `${x} ${from.y} ${x} ${to.y}`;
    lines.push({ machine: machine.id, link, from, to, path: `M${from.x} ${from.y}C${bends} ${to.x} ${to.y}` });
  };
  const [centerRight, centerBottom] = [center.x + center.width + GAP, center.y + center.height + GAP];
  map.left.forEach((machine, at) => {
    const box = boxAt(at, leftCount, leftColumn);
    boxes.set(machine.id, box);
    line(machine, incomingOf(machine), { x: box.x + wide + GAP, y: box.y + tall / 2 }, { x: center.x - GAP, y: dock(at, leftCount) });
  });
  map.right.forEach((machine, at) => {
    const box = boxAt(at, rightCount, rightColumn);
    const [y, mid, edge] = [dock(at, rightCount), box.y + tall / 2, box.x - GAP];
    const apart = incomingOf(machine) === undefined ? 0 : 5; // both of its lines are here, one over the other
    boxes.set(machine.id, box);
    line(machine, outgoingOf(machine), { x: centerRight, y: y - apart / 2 }, { x: edge, y: mid - apart });
    line(machine, incomingOf(machine), { x: edge, y: mid + apart }, { x: centerRight, y: y + apart / 2 });
  });
  const row = TOP + columns + 44;
  const { length: under } = map.bottom;
  const each = under === 0 ? 0 : Math.min(wide, (width - (under - 1) * 14) / under);
  map.bottom.forEach((machine, at) => {
    const place = at - (under - 1) / 2;
    const [mid, docked] = [width / 2 + place * (each + 14), width / 2 + place * 46];
    boxes.set(machine.id, { x: mid - each / 2, y: row, width: each, height: 52 });
    line(machine, incomingOf(machine), { x: mid - 12, y: row - GAP }, { x: docked - 9, y: centerBottom }, true);
    line(machine, outgoingOf(machine), { x: docked + 9, y: centerBottom }, { x: mid + 12, y: row - GAP }, true);
  });
  return {
    height: under === 0 ? TOP + columns + 8 : row + 60, isCompact, center, boxes, lines, leftColumn, rightColumn,
    moreLeft: map.moreLeft > 0 ? boxAt(map.left.length, leftCount, leftColumn) : undefined, moreRight: map.moreRight > 0 ? boxAt(map.right.length, rightCount, rightColumn) : undefined,
  };
}
