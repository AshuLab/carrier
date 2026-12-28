import type { AskMachine } from '../../connection/machine.ts';
import type { MachineReplies, Sharing } from '../../../../src/client/connection/protocol.ts';
import { resource } from '../base/resource.ts';
import { saver } from '../../../../src/client/base/saver.ts';
import { store } from '../../../../src/client/base/store.ts';

/** How often it is read while it is on screen: nothing says when a device comes or goes. */
export const SHARING_MS = 5000;
/** The port the tunnel takes on the other device: not the server's own, which a Carrier there may use. */
const TUNNEL_PORT = 47771;

/** Letting other devices use this machine: on or off, who uses it, and how one gets in. */
export function sharingStore(ask: AskMachine) {
  const follow = (read: () => void) => {
    read();
    const every = setInterval(read, SHARING_MS);
    return () => clearInterval(every);
  };
  const status = resource(follow, () => ask('sharing', {}));
  const changes = saver(() => void status.refresh());
  const secret = store<{ shown?: MachineReplies['sharingToken'] }>({});
  const show = async () => {
    const shown = await changes.save('token', () => ask('sharingToken', {}));
    if (shown !== undefined) secret.set({ shown });
  };
  return {
    ...status,
    stop: () => {
      status.stop();
      secret.set({ shown: undefined }); // the token is on screen only while the person looks at it
    },
    changes,
    turnOn: () => changes.save('sharing', () => ask('startSharing', {})),
    turnOff: () => changes.save('sharing', () => ask('stopSharing', {})),
    /** Whether it starts when the person logs in and again if it fails, and so does not need the app. */
    keep: (on: boolean) => changes.save('keep', () => ask('keepSharing', { on })),
    block: (device: string) => changes.save(device, () => ask('blockDevice', { device })),
    allow: (device: string) => changes.save(device, () => ask('allowDevice', { device })),
    /** The token and the code that has it, shown when the person asks. */
    token: { state: secret.state, subscribe: secret.subscribe, show, hide: () => secret.set({ shown: undefined }) },
    /** For a line that is copied with it in, which nobody sees. */
    tokenToCopy: async () => (await changes.save('token', () => ask('sharingToken', {})))?.token,
    /** Makes a new token: every device that used the old one is out. */
    renewToken: async () => {
      const made = await changes.save('token', () => ask('renewSharingToken', {}));
      if (made !== undefined && secret.state().shown !== undefined) await show();
    },
  };
}
export type SharingStore = ReturnType<typeof sharingStore>;

/** How the login job that keeps it running stands. */
export function keptState({ startup, running, tailscale }: Sharing): 'off' | 'on' | 'waitingForTailscale' | 'notRunning' {
  if (startup.installed === false) return 'off';
  if (running) return 'on';
  return tailscale.installed && tailscale.state !== 'Running' ? 'waitingForTailscale' : 'notRunning';
}

export type TailscaleState = 'notInstalled' | 'signedOut' | 'stopped' | 'running';
export function tailscaleState({ tailscale }: Sharing): TailscaleState {
  if (tailscale.installed === false) return 'notInstalled';
  if (tailscale.state === 'Running') return 'running';
  return tailscale.state === 'NeedsLogin' || tailscale.state === 'NeedsMachineAuth' ? 'signedOut' : 'stopped';
}

/** What another machine types to add this one; undefined while it is off. */
export function sharedAddress({ listen, tailscale }: Sharing): string | undefined {
  if (listen === null) return undefined;
  const name = tailscale.installed && tailscale.state === 'Running' && tailscale.ips.includes(listen.host) ? tailscale.dnsName : null;
  return `${name ?? listen.host}:${listen.port}`;
}

/** The way in without Tailscale: the command that opens an SSH tunnel on the other device, through one of the names of `ssh.hosts`, and the address to type there. */
export function tunnel({ listen, ssh }: Sharing, host = ssh.hosts[0]): { command: string; address: string; /** What tries it from the other device: it answers 200. */ test: (token: string) => string } | undefined {
  if (listen === null || host === undefined) return undefined;
  return { test: (token) => `curl -i --oauth2-bearer ${token} http://127.0.0.1:${TUNNEL_PORT}/info`, command: `ssh -N -L ${TUNNEL_PORT}:${listen.host}:${listen.port} ${ssh.user}@${host}`, address: `127.0.0.1:${TUNNEL_PORT}` };
}
