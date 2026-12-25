import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { z } from 'zod';
import { hostName, hostUrl } from './host-address.ts';
import type { checkHost } from './host-check.ts';
import { MachineRefused } from './refused.ts';
import { hostIcons, type MachineRequest } from './requests.ts';

const kept = z.object({ hosts: z.array(z.object({ id: z.uuid(), name: z.string(), url: z.string(), icon: z.enum(hostIcons).optional(), token: z.string().optional() })) });
type Kept = z.infer<typeof kept>['hosts'][number];
/** A host as a front-end sees it: that it has a token, and never which. */
export type HostRecord = Omit<Kept, 'token'> & { hasToken: boolean };

type Fields<Command extends MachineRequest['cmd']> = Omit<Extract<MachineRequest, { cmd: Command }>, 'cmd'>;

const shown = ({ token, ...host }: Kept): HostRecord => ({ ...host, hasToken: token !== undefined });
const typed = (text: string | undefined) => text?.trim() || undefined;
function nameOf(name: string | undefined, url: string): string {
  const chosen = typed(name) ?? hostName(url);
  if (chosen.length > 100) throw new MachineRefused('The name is longer than 100 characters', 'host.nameTooLong', { max: 100 });
  return chosen;
}

/** The other machines this one uses, with their tokens, in one file only the user reads. It is this client's list, apart from the Mac app's. */
export function hostsFile(path: string, check: typeof checkHost) {
  const read = (): Kept[] => {
    let text: string;
    try {
      text = readFileSync(path, 'utf8');
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return [];
      throw error;
    }
    try {
      return kept.parse(JSON.parse(text)).hosts;
    } catch {
      throw new MachineRefused(`${path} cannot be read. Correct it, or delete it to start again`, 'host.fileInvalid', { path }); // never written over: it holds tokens; and not why, which could quote one
    }
  };
  const write = (hosts: Kept[]) => {
    mkdirSync(dirname(path), { recursive: true, mode: 0o700 });
    const temporary = `${path}.${process.pid}.tmp`;
    try {
      writeFileSync(temporary, `${JSON.stringify({ hosts }, null, 2)}\n`, { mode: 0o600 });
      renameSync(temporary, path);
    } finally {
      rmSync(temporary, { force: true });
    }
  };
  const known = (id: string) => {
    const host = read().find((one) => one.id === id);
    if (host === undefined) throw new MachineRefused('That host is not in the list any more', 'host.unknown');
    return host;
  };
  return {
    list: () => read().map(shown),
    /** Keeps a server that answered; one that did not is refused with why. */
    add: async ({ address, name, token, icon }: Fields<'addHost'>): Promise<HostRecord> => {
      const url = hostUrl(address);
      const host: Kept = { id: randomUUID(), name: nameOf(name, url), url, icon, token: typed(token) };
      await check(url, host.token);
      const hosts = read(); // after the wait: another tab can have changed it
      if (hosts.some((one) => one.url === url)) throw new MachineRefused(`${url} is already in the list`, 'host.taken', { url });
      write([...hosts, host]);
      return shown(host);
    },
    /** What is left out stays; an empty token is no token, and an empty name the address's. */
    edit: ({ hostId, address, name, token, icon }: Fields<'editHost'>): HostRecord => {
      const before = known(hostId);
      const url = address === undefined ? before.url : hostUrl(address);
      const hosts = read();
      if (hosts.some((one) => one.url === url && one.id !== hostId)) throw new MachineRefused(`${url} is already in the list`, 'host.taken', { url });
      // a token is of the server it was given for: it never goes to another address unless it is typed again
      const next: Kept = { ...before, url, name: name === undefined ? before.name : nameOf(name, url), icon: icon ?? before.icon, token: token !== undefined ? typed(token) : url === before.url ? before.token : undefined };
      write(hosts.map((one) => (one.id === hostId ? next : one)));
      return shown(next);
    },
    remove: ({ hostId }: Fields<'removeHost'>): void => {
      known(hostId);
      write(read().filter((one) => one.id !== hostId));
    },
    /** Where a host is and its token, for the connection to it; never for a front-end. */
    reach: (hostId: string): { url: string; token?: string } | undefined => {
      const host = read().find((one) => one.id === hostId);
      return host === undefined ? undefined : { url: host.url, ...(host.token !== undefined && { token: host.token }) };
    },
  };
}
export type HostsFile = ReturnType<typeof hostsFile>;
