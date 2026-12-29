import { sessionsPlacesOf, sessionsSocketIn } from '../../../config/places.ts';
import type { MachinePorts } from '../../../machine/answer.ts';
import type { HostsFile } from '../../../machine/hosts.ts';
import { MachineRefused } from '../../../machine/refused.ts';
import { hostConnector, HostUnreachable, RequestRefused } from '../../../sessions/remote-host.ts';
import { connectControl, ControlUnreachable } from '../control-client.ts';

// it tries the host before it answers, in steps of 15 seconds
const TRY_MS = 60_000;

/** Tells a sessions service, this machine's or another's, that its agents may use a host. */
export const allowHostOn = (folder: string, reach: HostsFile['reach']): MachinePorts['allowHost'] => async (on, host) => {
  const server = on === 'local' ? undefined : reach(on);
  if (on !== 'local' && server === undefined) throw new MachineRefused('That host is not in the list any more', 'host.unknown');
  try {
    const service = server === undefined ? await connectControl(sessionsSocketIn(sessionsPlacesOf(folder).state), { timeoutMs: TRY_MS }) : await hostConnector({ requestTimeoutMs: TRY_MS })({ address: server.url, token: server.token });
    try {
      await service.request('allowHost', host);
    } finally {
      service.close();
    }
  } catch (error) {
    if (error instanceof RequestRefused) throw new MachineRefused(error.message, error.code, error.params);
    if (error instanceof HostUnreachable || error instanceof ControlUnreachable) throw new MachineRefused('The host of this session did not answer');
    throw error;
  }
};
