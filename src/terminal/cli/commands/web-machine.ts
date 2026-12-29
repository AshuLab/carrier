import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { engineConfigPathOf, enginePlacesOf, serverStatePathOf, serverTokenPathOf, webDictationPathsOf, webHostsPathOf } from '../../../config/places.ts';
import { defaultPort } from '../../../connection/access/address.ts';
import { serverToken } from '../../../connection/access/identity.ts';
import { runningServer } from '../../../connection/access/state.ts';
import { tailscaleInfo } from '../../../connection/access/tailscale.ts';
import { machineAnswers } from '../../../machine/answer.ts';
import { localCleanup } from '../../../machine/cleanup.ts';
import { dictationsFile } from '../../../machine/dictations.ts';
import { githubPictures } from '../../../machine/github-picture.ts';
import { checkHost } from '../../../machine/host-check.ts';
import { hostsFile } from '../../../machine/hosts.ts';
import { lookAtPrograms, realProgramsHost } from '../../../machine/programs.ts';
import { MachineRefused } from '../../../machine/refused.ts';
import { openFile } from '../../../machine/open-file.ts';
import { showFile } from '../../../machine/show-file.ts';
import { isRemoteLoginOn, sshWays } from '../../../machine/sharing.ts';
import { CliError } from '../cli-error.ts';
import { loadConfigFile, noConfig } from '../config-file.ts';
import { pidAt, startDetached } from '../detached.ts';
import { allowHostOn } from './allow-host.ts';
import { serverAllow, serverBlock, serverNewToken } from './server-access.ts';
import { serverCode } from './server-code.ts';
import { serverInstall, serverStart, serverStop, serverUninstall } from './server-control.ts';
import { serverReport } from './server-report.ts';

/** A command's own failure as the page's. The end of a log is not said here, where it could hold a secret: where the log is, is. */
function asRefused(error: unknown): never {
  if (error instanceof CliError) throw new MachineRefused([error.lines[0], error.lines.find((line) => line.startsWith('Log: '))].filter(Boolean).join(' '));
  throw error;
}
const command = <Result>(run: () => Result): Result => {
  try {
    return run();
  } catch (error) {
    return asRefused(error);
  }
};

/** What `carrier start` does, for the page's button. */
export async function startFleet(folder: string): Promise<void> {
  const { socket, logs } = enginePlacesOf(folder);
  const configPath = engineConfigPathOf(folder);
  if ((await pidAt(socket)) !== undefined) return;
  try {
    if (!existsSync(configPath)) throw noConfig();
    loadConfigFile(configPath, folder); // refuses a config the detached run would only fail on
    await startDetached({ label: 'Carrier', args: ['--config', configPath], socketPath: socket, logPath: join(logs, 'start.log') });
  } catch (error) {
    asRefused(error);
  }
}

function placesOf(folder: string) {
  const { logs } = enginePlacesOf(folder);
  const place = (path: string) => ({ path, exists: existsSync(path) });
  return { folder: place(folder), logs: place(logs), startLog: place(join(logs, 'start.log')) };
}

/** What `carrier web` does for its page on this machine: the commands a person would type. */
export function webMachine(folder: string) {
  const hosts = hostsFile(webHostsPathOf(folder), checkHost);
  const status = async () => {
    const [report, remoteLogin] = await Promise.all([serverReport(folder), isRemoteLoginOn(realProgramsHost)]);
    return { ...report, remoteLogin, ssh: sshWays(report.tailscale), canKeep: process.platform === 'darwin' };
  };
  return {
    hosts,
    answer: machineAnswers({
      startFleet: () => startFleet(folder),
      programs: () => lookAtPrograms(realProgramsHost),
      places: () => placesOf(folder),
      showFile: (path) => showFile(realProgramsHost, path),
      openFile: (path) => openFile(realProgramsHost, path),
      githubPicture: githubPictures(),
      hosts,
      allowHost: allowHostOn(folder, hosts.reach),
      dictations: dictationsFile(webDictationPathsOf(folder)),
      cleanup: localCleanup(),
      sharing: {
        status,
        start: async () => {
          const { startup, tailscale } = await serverReport(folder);
          // on Tailscale when it runs, else only an SSH tunnel reaches it; with the login job, the job says where
          const host = tailscale.installed && tailscale.state === 'Running' ? tailscale.ips[0] : undefined;
          await serverStart(folder, startup.installed ? {} : { listen: `${host ?? '127.0.0.1'}:${defaultPort}` }).catch(asRefused);
        },
        stop: async () => void (await serverStop(folder).catch(asRefused)),
        keep: async (on) => {
          const { listen, tailscale } = await serverReport(folder);
          // the job finds the address of Tailscale each time, since it can change
          if (on) return void (await serverInstall(folder, { listen: tailscale.installed ? `tailscale:${defaultPort}` : `127.0.0.1:${defaultPort}` }).catch(asRefused));
          await serverUninstall(folder).catch(asRefused);
          if (listen !== null) await serverStart(folder, { listen: `${listen.host}:${listen.port}` }).catch(asRefused); // it ran, and only the job was to go
        },
        token: async () => {
          const token = command(() => serverToken(serverTokenPathOf(folder)));
          return { token, link: serverCode(runningServer(serverStatePathOf(folder)), await tailscaleInfo(), token)?.link ?? null };
        },
        renewToken: () => void command(() => serverNewToken(folder)),
        block: (device) => void command(() => serverBlock(folder, device)),
        allow: (device) => void command(() => serverAllow(folder, device)),
      },
    }),
  };
}
