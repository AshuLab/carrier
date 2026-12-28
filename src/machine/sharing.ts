import { networkInterfaces, hostname, userInfo } from 'node:os';
import type { BlockedDevice, SeenDevice } from '../connection/access/devices.ts';
import type { ProgramsHost } from './programs.ts';
import type { TailscaleInfo } from '../connection/access/tailscale.ts';

/** Letting other devices use this machine (`carrier server`): whether it is on and where, who uses it and how one gets in. The token is never here. */
export type Sharing = {
  running: boolean;
  listen: { host: string; port: number } | null;
  pid: number | null;
  startedAt: number | null;
  serverId: string | null;
  version: string | null;
  /** The login job that keeps it running, which only macOS has. */
  startup: { installed: boolean; loaded: boolean; stale: boolean };
  canKeep: boolean;
  supervised: boolean;
  tokenFile: string;
  idFile: string;
  tailscale: TailscaleInfo;
  /** The address a phone reaches and the link of its code, with no token; null when no phone reaches it. */
  code: { address: string; link: string } | null;
  devices: SeenDevice[];
  /** Null when the file cannot be read. */
  blocked: BlockedDevice[] | null;
  /** How another device reaches this machine with SSH, for the tunnel: the best name first. */
  ssh: { user: string; hosts: string[] };
  /** Whether macOS lets another device open an SSH session here; null elsewhere. */
  remoteLogin: boolean | null;
};

/** The service is there only while Remote Login is on, and asking needs no administrator. */
export const isRemoteLoginOn = async ({ system, run }: Pick<ProgramsHost, 'system' | 'run'>): Promise<boolean | null> => (system === 'darwin' ? (await run('/bin/launchctl', ['print', 'system/com.openssh.sshd'], 5000)).code === 0 : null);

/** The names of this machine for SSH: its own on the network, its address there and its name in Tailscale. */
export function sshWays(tailscale: TailscaleInfo, { name = hostname(), interfaces = networkInterfaces(), user = userInfo().username } = {}): Sharing['ssh'] {
  const local = name === '' || name.includes('.') ? name : `${name}.local`;
  const lan = Object.values(interfaces).flatMap((list) => list ?? []).find(({ family, internal, address }) => family === 'IPv4' && internal === false && /^(10|192\.168|172\.(1[6-9]|2\d|3[01]))\./.test(address))?.address;
  const tailnet = tailscale.installed && tailscale.state === 'Running' ? tailscale.dnsName : null;
  return { user, hosts: [...new Set([local, lan, tailnet].filter((host): host is string => typeof host === 'string' && host !== ''))] };
}
