import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { LogLevel } from '@ashulab/universal-logger';
import { controlSocketIn, engineConfigPathOf, enginePlacesOf, sessionsPlacesOf, sessionsSocketIn, webLogPathOf, webStatePathOf } from '../../../config/places.ts';
import { webAccess } from '../../../connection/web/access.ts';
import { startWebServer, type StartFleet } from '../../../connection/web/server.ts';
import { askRunning, removeWebState, writeWebState } from '../../../connection/web/state.ts';
import { installFileLogging } from '../../../logging/logger.ts';
import type { Flags } from '../args.ts';
import { CliError } from '../cli-error.ts';
import { loadConfigFile, noConfig } from '../config-file.ts';
import { pidAt, startDetached } from '../detached.ts';
import { openWebPage } from '../open-url.ts';

const defaultPort = 47780;
/** The page as `pnpm build:web` leaves it: the same path from `src/` and from `dist/`. */
const pageFolder = fileURLToPath(new URL('../../../../web/dist', import.meta.url));

function portOf(value: string | undefined): number {
  if (value === undefined) return defaultPort;
  const port = /^\d{1,5}$/.test(value) ? Number(value) : 0;
  if (port < 1024 || port > 65_535) throw new CliError(2, '--port takes a number from 1024 to 65535');
  return port;
}

/** What `carrier start` does, for the page's button. The end of Fleet's log is not said here, where it could hold a secret: the log is. */
export const fleetStarter = (folder: string): StartFleet => async () => {
  const { socket, logs } = enginePlacesOf(folder);
  const configPath = engineConfigPathOf(folder);
  const logPath = join(logs, 'start.log');
  if ((await pidAt(socket)) !== undefined) return {};
  try {
    if (!existsSync(configPath)) throw noConfig();
    loadConfigFile(configPath, folder); // refuses a config the detached run would only fail on
  } catch (error) {
    if (error instanceof CliError) return { problem: error.message };
    throw error;
  }
  try {
    await startDetached({ label: 'Carrier', args: ['--config', configPath], socketPath: socket, logPath });
    return {};
  } catch (error) {
    if (error instanceof CliError) return { problem: `${error.lines[0]} Log: ${logPath}` };
    throw error;
  }
};

/**
 * `carrier web`: Carrier in the browser of this machine, in the foreground until a signal. With one already running it opens another tab of that one and ends.
 * It starts the sessions service when the page asks for it and it is not running, like `carrier server`, and Fleet only when the person asks for it.
 */
export async function webCommand(folder: string, flags: Flags): Promise<number | undefined> {
  const port = portOf(flags.port);
  const statePath = webStatePathOf(folder);
  const running = await askRunning(statePath);
  if (running !== undefined) {
    const url = openWebPage(running.port, running.code);
    process.stdout.write(`Carrier web is already running on http://127.0.0.1:${running.port}: opened another tab.\nIf the browser did not open, use this link once, within two minutes:\n${url}\n`);
    return 0;
  }
  if (!existsSync(join(pageFolder, 'index.html'))) throw new CliError(1, 'this Carrier has no web page in it.', 'From a clone, build it with: pnpm build:web');

  installFileLogging(webLogPathOf(folder), LogLevel.INFO);
  const access = webAccess();
  const sockets = { engine: controlSocketIn(enginePlacesOf(folder).state), sessions: sessionsSocketIn(sessionsPlacesOf(folder).state) };
  let web: Awaited<ReturnType<typeof startWebServer>>;
  try {
    web = await startWebServer({
      port, folder: pageFolder, access, sockets, startFleet: fleetStarter(folder),
      starts: { sessions: async () => void (await startDetached({ label: 'The sessions service', args: ['sessions-host'], socketPath: sockets.sessions, logPath: join(sessionsPlacesOf(folder).logs, 'start.log') })) },
    });
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'EADDRINUSE') throw new CliError(1, `port ${port} is taken by another program.`, 'Choose another one with: carrier web --port <number>');
    throw new CliError(1, `could not listen on 127.0.0.1:${port}: ${error instanceof Error ? error.message : String(error)}`);
  }
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) {
    process.once(signal, () => {
      removeWebState(statePath, access.key);
      web.close();
      process.exit(0);
    });
  }
  writeWebState(statePath, { port: web.port, key: access.key });
  const url = openWebPage(web.port, access.newCode());
  process.stdout.write(`Carrier web is running on http://127.0.0.1:${web.port}. Ctrl+C ends it.\nIf the browser did not open, use this link once, within two minutes:\n${url}\n`);
  return undefined;
}
