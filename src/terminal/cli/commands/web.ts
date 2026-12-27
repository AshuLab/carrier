import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { LogLevel } from '@ashulab/universal-logger';
import { audioPlacesOf, controlSocketIn, desktopPathsOf, enginePlacesOf, sessionsPlacesOf, sessionsSocketIn, webLogPathOf, webStatePathOf } from '../../../config/places.ts';
import { webAccess, type WebAccess } from '../../../connection/web/access.ts';
import { serveAttached } from '../../../connection/web/attached.ts';
import { startWebServer } from '../../../connection/web/server.ts';
import { askRunning, removeWebState, writeWebState } from '../../../connection/web/state.ts';
import { installFileLogging } from '../../../logging/logger.ts';
import type { Flags } from '../args.ts';
import { CliError } from '../cli-error.ts';
import { startDetached } from '../detached.ts';
import { openWebPage } from '../open-url.ts';
import { olderServices, replaceOlder } from './older-services.ts';
import { webMachine } from './web-machine.ts';

const defaultPort = 47780;
/** The page as `pnpm build:web` leaves it: the same path from `src/` and from `dist/`. */
const pageFolder = fileURLToPath(new URL('../../../../web/dist', import.meta.url));

function portOf(value: string | undefined): number {
  if (value === undefined) return defaultPort;
  const port = /^\d{1,5}$/.test(value) ? Number(value) : 0;
  if (port < 1024 || port > 65_535) throw new CliError(2, '--port takes a number from 1024 to 65535');
  return port;
}

/** Serves the page of this Carrier. It starts the sessions service and the audio core when the page asks for them and they are not running, like `carrier server`, and Fleet only when the person asks for it. */
async function serve(folder: string, port: number, access: WebAccess) {
  const machine = webMachine(folder);
  const { sessions, audio, fleet, server } = olderServices(folder);
  await replaceOlder({ sessions, audio }); // before the page connects to them
  const sockets = { engine: controlSocketIn(enginePlacesOf(folder).state), sessions: sessionsSocketIn(sessionsPlacesOf(folder).state), audio: audioPlacesOf(folder).socket };
  try {
    const web = await startWebServer({
      port, folder: pageFolder, access, sockets, machine: machine.answer, hosts: machine.hosts.reach,
      starts: {
        sessions: async () => void (await startDetached({ label: 'The sessions service', args: ['sessions-host'], socketPath: sockets.sessions, logPath: join(sessionsPlacesOf(folder).logs, 'start.log') })),
        audio: async () => void (await startDetached({ label: 'The audio core', args: ['audio-host'], socketPath: sockets.audio, logPath: join(audioPlacesOf(folder).logs, 'start.log') })),
      },
    });
    setTimeout(() => void replaceOlder({ fleet, server }), 1000).unref(); // what they say goes to the output, where the app waits for one line first
    return web;
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'EADDRINUSE') throw new CliError(1, `port ${port} is taken by another program.`, 'Choose another one with: carrier web --port <number>');
    throw new CliError(1, `could not listen on 127.0.0.1:${port}: ${error instanceof Error ? error.message : String(error)}`);
  }
}

/**
 * `carrier web`: Carrier in the browser of this machine, in the foreground until a signal. With one already running it opens another tab of that one and ends.
 * `--attached` is the one of the desktop app: its own, whatever else runs, until the app goes.
 */
export async function webCommand(folder: string, flags: Flags): Promise<number | undefined> {
  const port = portOf(flags.port);
  const statePath = webStatePathOf(folder);
  const running = flags.attached ? undefined : await askRunning(statePath);
  if (running !== undefined) {
    const url = openWebPage(running.port, running.code);
    process.stdout.write(`Carrier web is already running on http://127.0.0.1:${running.port}: opened another tab.\nIf the browser did not open, use this link once, within two minutes:\n${url}\n`);
    return 0;
  }
  if (!existsSync(join(pageFolder, 'index.html'))) throw new CliError(1, 'this Carrier has no web page in it.', 'From a clone, build it with: pnpm build:web');

  installFileLogging(flags.attached ? desktopPathsOf(folder).log : webLogPathOf(folder), LogLevel.INFO);
  if (flags.attached) {
    if (await serveAttached(process.stdin, process.stdout, (access) => serve(folder, port, access))) return 0;
    throw new CliError(2, '--attached is for the desktop app, which says its token first');
  }
  const access = webAccess();
  const web = await serve(folder, port, access);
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
