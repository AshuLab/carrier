import { spawn } from 'node:child_process';

const MARK = '__carrier_path__';
const SHELL_MS = 5000;

/** The environment without what an AppImage put in it for itself: its libraries would break the programs an agent runs, and its folder goes away with the app. */
export function withoutAppImage({ APPDIR: folder, APPIMAGE: _file, ARGV0: _name, OWD: _from, ...rest }: NodeJS.ProcessEnv): NodeJS.ProcessEnv {
  if (folder === undefined) return rest;
  const own = (part: string) => part === folder || part.startsWith(`${folder}/`);
  return Object.fromEntries(
    Object.entries(rest).flatMap(([name, value = '']) => {
      const parts = value.split(':');
      const kept = parts.filter((part) => own(part) === false);
      if (kept.length === parts.length) return [[name, value]];
      return kept.some((part) => part !== '') ? [[name, kept.filter((part) => part !== '').join(':')]] : [];
    }),
  );
}

/** The PATH the person's shell ends up with; undefined when it does not say it in time. It reads all of their start files, so it is asked once, when Carrier starts. */
export function shellPath(shell: string, env: NodeJS.ProcessEnv, most = SHELL_MS): Promise<string | undefined> {
  return new Promise((resolve) => {
    // a group of its own, for what the start files leave running to go with it
    const child = spawn(shell, ['-ilc', `printf %s ${MARK} "$PATH" ${MARK}`], { env, stdio: ['ignore', 'pipe', 'ignore'], detached: true });
    let said = '';
    const end = (path?: string) => {
      clearTimeout(late);
      resolve(path || undefined);
      child.stdout.destroy();
      try {
        process.kill(-child.pid!, 'SIGKILL');
      } catch {} // it ended by itself
    };
    const late = setTimeout(end, most);
    child.once('error', () => (clearTimeout(late), resolve(undefined)));
    child.stdout.setEncoding('utf8').on('data', (text: string) => {
      said += text;
      const [, path, after] = said.split(MARK);
      if (after !== undefined) end(path);
    });
    child.stdout.once('end', () => end());
  });
}

/** What Carrier and its agents run with: an app opened from a menu does not get the PATH of the terminal, where `claude`, `codex` and `gh` are. */
export async function personsEnvironment(from: NodeJS.ProcessEnv = process.env): Promise<NodeJS.ProcessEnv> {
  const env = withoutAppImage(from);
  const said = await shellPath(env.SHELL || '/bin/sh', env);
  if (said === undefined) return env;
  return { ...env, PATH: [...new Set([...said.split(':'), ...(env.PATH ?? '').split(':')])].filter(Boolean).join(':') };
}
