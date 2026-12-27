import { execFile } from 'node:child_process';
import { version } from '../protocol/version.ts';
import { resolveBinary } from '../harnesses/common.ts';

export type Program = { found: false } | { found: true; path: string; version?: string; /** Absent when nobody could tell. */ signedIn?: boolean };

/** What the look at the programs asks of the machine. */
export interface ProgramsHost {
  system: NodeJS.Platform;
  /** The program on the PATH; throws when there is none. */
  resolve(name: string): string;
  /** This `carrier`, and the PATH it was started with, which is the one Fleet and the server get from it. */
  self: { carrier: { path: string; version: string }; /** Only for a `carrier` that is a script. */ node?: { path: string; version: string }; path: string };
  run(command: string, args: string[], timeoutMs: number): Promise<{ code: number | undefined; output: string }>;
}

const isScript = process.versions.bun === undefined;
export const realProgramsHost: ProgramsHost = {
  system: process.platform,
  resolve: (name) => resolveBinary(name),
  self: {
    carrier: { path: isScript ? process.argv[1]! : process.execPath, version },
    ...(isScript && { node: { path: process.execPath, version: process.versions.node } }),
    path: process.env.PATH ?? '',
  },
  run: (command, args, timeout) =>
    new Promise((resolve) =>
      execFile(command, args, { timeout, killSignal: 'SIGKILL', encoding: 'utf8', env: { ...process.env, GH_PROMPT_DISABLED: '1', GH_NO_UPDATE_NOTIFIER: '1' } }, (error, stdout, stderr) =>
        resolve({ code: error === null ? 0 : typeof error.code === 'number' ? error.code : undefined, output: stdout + stderr })),
    ),
};

/** The programs a session and Fleet need besides the agents: `git`, and `gh` for the pull requests. Only whether `gh` is signed in is read, nothing of the account. */
export async function lookAtPrograms({ system, resolve, run, self }: ProgramsHost): Promise<{ system: NodeJS.Platform; git: Program; gh: Program } & ProgramsHost['self']> {
  const find = (name: string) => {
    try {
      return resolve(name);
    } catch {
      return undefined;
    }
  };
  const git = async (): Promise<Program> => {
    const path = find('git');
    if (path === undefined) return { found: false };
    // the `git` of macOS asks to install the developer tools when they are missing, so it is not run until they are there
    if (system === 'darwin' && path === '/usr/bin/git' && (await run('/usr/bin/xcode-select', ['-p'], 5000)).code !== 0) return { found: false };
    const { code, output } = await run(path, ['--version'], 5000);
    if (code !== 0) return { found: false };
    const version = /\d+(\.\d+)+/.exec(output)?.[0];
    return { found: true, path, ...(version !== undefined && { version }) };
  };
  const gh = async (): Promise<Program> => {
    const path = find('gh');
    if (path === undefined) return { found: false };
    const { code, output } = await run(path, ['auth', 'status'], 10_000); // it asks GitHub
    if (code === undefined || output.includes('error connecting to')) return { found: true, path };
    return { found: true, path, signedIn: code === 0 };
  };
  const [gitFound, ghFound] = await Promise.all([git(), gh()]);
  return { system, git: gitFound, gh: ghFound, ...self };
}
