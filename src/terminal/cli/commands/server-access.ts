import { serverBlockedPathOf, serverDevicesPathOf, serverStatePathOf, serverTokenPathOf } from '../../../config/places.ts';
import { allowDevice, blockDevice, readBlocked, readDevices, tunnelId } from '../../../connection/access/devices.ts';
import { renewServerToken } from '../../../connection/access/identity.ts';
import { runningServer } from '../../../connection/access/state.ts';
import { version } from '../../../protocol/version.ts';
import { CliError } from '../cli-error.ts';

const said = (text: string) => process.stdout.write(`${text}\n`);

/** A server of another version may not read these files again: it is said, since the change would hold only after a restart. */
function sayWhenItHolds(folder: string) {
  const running = runningServer(serverStatePathOf(folder));
  if (running !== undefined && running.version !== version) said(`The server that runs is ${running.version} and this is ${version}: stop it and start it for the change to hold.`);
}

/** The one device `wanted` names, by its id or its name; a name two devices share is refused, so the wrong one is never chosen. */
function pick<D extends { id: string; name: string }>(devices: D[], wanted: string, none: string): D {
  const found = devices.filter((device) => device.id === wanted);
  const matches = found.length > 0 ? found : devices.filter((device) => device.name === wanted);
  if (matches.length === 1) return matches[0]!;
  if (matches.length > 1) throw new CliError(2, `${matches.length} devices are called ${wanted}. Use the id:`, ...matches.map((device) => `  ${device.id}`));
  throw new CliError(1, none);
}

/** Runs a change of the access files, with what is wrong with one of them as the command's own error. */
function changing<T>(change: () => T): T {
  try {
    return change();
  } catch (error) {
    if (error instanceof CliError) throw error;
    throw new CliError(1, error instanceof Error ? error.message : String(error));
  }
}

/** `carrier server block <device>`: a device the server has seen, by name or id, no longer connects, even with the token; a server that runs ends its connections within a second or so. */
export function serverBlock(folder: string, wanted: string): number {
  const path = serverBlockedPathOf(folder);
  return changing(() => {
    const seen = readDevices(serverDevicesPathOf(folder), { running: runningServer(serverStatePathOf(folder)) !== undefined });
    if (wanted === tunnelId) throw new CliError(2, 'A client that comes through an SSH tunnel cannot be told from another, so it cannot be blocked.', 'To end them all: carrier server new-token');
    const device = pick(seen, wanted, `No device called ${wanted} has connected lately. \`carrier server status\` lists them.`);
    blockDevice(path, device);
    said(`${device.name} is blocked. If you lost it, remove it from Tailscale too.`);
    sayWhenItHolds(folder);
    return 0;
  });
}

/** `carrier server allow <device>`: a blocked device can connect again. */
export function serverAllow(folder: string, wanted: string): number {
  const path = serverBlockedPathOf(folder);
  return changing(() => {
    const device = pick(readBlocked(path), wanted, `No device called ${wanted} is blocked.`);
    allowDevice(path, device.id);
    said(`${device.name} can connect again.`);
    sayWhenItHolds(folder);
    return 0;
  });
}

/** `carrier server new-token`: a new token in the token file, which it does not print. Whoever came in with the old one is out; own devices of Tailscale stay. */
export function serverNewToken(folder: string): number {
  return changing(() => {
    renewServerToken(serverTokenPathOf(folder));
    said(`The token is new, in ${serverTokenPathOf(folder)}. The devices that used the old one need it; your own Tailscale devices do not.`);
    sayWhenItHolds(folder);
    return 0;
  });
}
