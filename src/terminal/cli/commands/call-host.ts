import { join } from 'node:path';
import { CallHostBusy, startCallHost } from '../../../call/host.ts';
import { audioPlacesOf, sessionsPlacesOf } from '../../../config/places.ts';
import { serviceReach } from '../../../connection/join.ts';
import { CliError } from '../cli-error.ts';
import { startDetached } from '../detached.ts';

/** `carrier call-host`: the calls of phones in the foreground, from the Carrier folder alone, until the idle exit or a signal. */
export async function callHostCommand(folder: string) {
  const sockets = { engine: '', sessions: sessionsPlacesOf(folder).socket, audio: audioPlacesOf(folder).socket };
  const reach = serviceReach(sockets, {
    sessions: async () => void (await startDetached({ label: 'The sessions service', args: ['sessions-host'], socketPath: sockets.sessions, logPath: join(sessionsPlacesOf(folder).logs, 'start.log') })),
    audio: async () => void (await startDetached({ label: 'The audio core', args: ['audio-host'], socketPath: sockets.audio, logPath: join(audioPlacesOf(folder).logs, 'start.log') })),
  });
  try {
    await startCallHost({ reach });
  } catch (error) {
    throw new CliError(1, error instanceof CallHostBusy ? error.message : `the call service failed to start: ${error instanceof Error ? error.message : String(error)}`);
  }
  process.stdout.write(`Call service running (pid ${process.pid}).\n`);
}
