import { execFileSync, spawn, type ChildProcess } from 'node:child_process';
import { once } from 'node:events';
import { readFileSync, rmSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';

const folder = join(import.meta.dirname, '..');
const packed = process.env.CARRIER_IT_DESKTOP_APP;
/** The app of this clone, or the packed one the variable names. */
const [program, args] = packed === undefined ? [createRequire(import.meta.url)('electron') as unknown as string, [folder]] : [packed, []];

const MOST_MS = packed === undefined ? 20_000 : 90_000;
/** A packed app is opened for the first time: macOS checks it, and Rosetta translates all of the Intel one before it says a word. */
const FIRST_MS = packed === undefined ? MOST_MS : 300_000;
export const testMs = FIRST_MS + 2 * MOST_MS;

const until = async <Value>(look: () => Value | undefined | Promise<Value | undefined>, what: string, most = MOST_MS): Promise<Value> => {
  for (const end = Date.now() + most; Date.now() < end; await new Promise((resolve) => setTimeout(resolve, 100))) {
    const seen = await Promise.resolve().then(look).catch(() => undefined);
    if (seen) return seen;
  }
  throw new Error(`${what}: not within ${most / 1000} s`);
};

type Evaluated = { result?: { value?: unknown }; exceptionDetails?: object };

/** The page over the browser's own debugging connection. */
async function openPage(debugPort: number) {
  const { webSocketDebuggerUrl } = await until(async () => {
    const pages = (await (await fetch(`http://127.0.0.1:${debugPort}/json`)).json()) as { type: string; url: string; webSocketDebuggerUrl: string }[];
    return pages.find(({ type, url }) => type === 'page' && url.startsWith('http://127.0.0.1'));
  }, 'the window');
  const socket = new WebSocket(webSocketDebuggerUrl);
  await once(socket, 'open');
  let last = 0;
  const waiting = new Map<number, (result: Evaluated) => void>();
  socket.onmessage = ({ data }) => {
    const { id, result } = JSON.parse(data as string) as { id?: number; result: object };
    if (id !== undefined) waiting.get(id)?.(result);
  };
  const send = (method: string, params: object = {}) =>
    new Promise<Evaluated>((resolve) => {
      setTimeout(resolve, MOST_MS / 3, {}); // a page that is dying never answers, and one under Rosetta can take ten seconds
      waiting.set((last += 1), resolve);
      socket.send(JSON.stringify({ id: last, method, params }));
    });
  const evaluate = async (expression: string) => {
    const { result, exceptionDetails } = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    return exceptionDetails === undefined ? result?.value : undefined;
  };
  return { send, evaluate, until: (expression: string, most?: number) => until(() => evaluate(expression), expression, most) };
}

/** The real app, hidden, muted and with a microphone that is not the machine's, over a throwaway Carrier folder. */
export function desktopApp(home: string) {
  const running = new Set<ChildProcess>();
  const launch = () => {
    const child = spawn(program, [...args, '--remote-debugging-port=0', '--mute-audio', '--use-fake-device-for-media-stream', '--use-mock-keychain'], { env: { ...process.env, CARRIER_HOME: home, CARRIER_DESKTOP_HIDDEN: '1' }, stdio: ['ignore', 'ignore', 'inherit'] });
    running.add(child);
    const ended = once(child, 'exit').then(([code, signal]) => (running.delete(child), String(code ?? signal)));
    return { pid: child.pid!, ended, kill: (signal: NodeJS.Signals) => void child.kill(signal) };
  };
  return {
    home,
    launch,
    open: async () => {
      const portFile = join(home, 'desktop', 'browser', 'DevToolsActivePort');
      rmSync(portFile, { force: true });
      const app = launch();
      const gone = app.ended.then((how) => Promise.reject(new Error(`the app ended before it opened (${how})`)));
      const debugPort = await Promise.race([until(() => Number(readFileSync(portFile, 'utf8').split('\n')[0]), 'the debugging port', FIRST_MS), gone]);
      return { ...app, page: await openPage(debugPort) };
    },
    /** The `carrier web` an app started, by its parent. */
    carrierOf: (pid: number) => {
      const rows = execFileSync('ps', ['-axo', 'pid=,ppid=,command='], { encoding: 'utf8' }).split('\n').map((row) => /^\s*(\d+)\s+(\d+)\s+(.*)$/.exec(row));
      return Number(rows.find((row) => Number(row?.[2]) === pid && /--attached|carrier-web/.test(row![3]!))?.[1]);
    },
    isRunning: (pid: number) => {
      try {
        return process.kill(pid, 0);
      } catch {
        return false;
      }
    },
    until,
    close: async () => {
      await Promise.all([...running].map((child) => (child.kill('SIGKILL'), once(child, 'exit'))));
      execFileSync(process.execPath, [join(folder, '..', 'src', 'terminal', 'cli', 'main.ts'), 'chat', '--stop'], { env: { ...process.env, CARRIER_HOME: home }, stdio: ['ignore', 'ignore', 'inherit'] });
      rmSync(home, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
    },
  };
}
