import { createScopedLogger } from '@ashulab/universal-logger';
import { SessionsConfigInvalid, HostBusy, startSessionsHost } from '../../../sessions/host.ts';
import { CliError } from '../cli-error.ts';

/** `carrier sessions-host`: the sessions service in the foreground, from the Carrier folder alone, until a `stop` request, the idle exit or a signal. How a client's host runs, and how to debug it. */
export async function sessionsHostCommand() {
  try {
    await startSessionsHost();
  } catch (error) {
    if (error instanceof HostBusy) throw new CliError(1, error.message);
    if (error instanceof SessionsConfigInvalid) throw new CliError(1, ...error.message.split('\n'));
    createScopedLogger('cli').error('sessions service failed to start', error); // logging is installed by now: the stack goes to the log file
    throw new CliError(1, `the sessions service failed to start: ${error instanceof Error ? error.message : String(error)}`);
  }
  process.stdout.write(`Sessions service running (pid ${process.pid}).\n`);
}
