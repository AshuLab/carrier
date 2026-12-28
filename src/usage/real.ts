import { execFile, spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { open, readdir, readFile, stat } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { query as sdkQuery } from '@anthropic-ai/claude-agent-sdk';
import Database from 'better-sqlite3';
import { realClock } from '../orchestration/clock.ts';
import { listLocalModels } from '../harnesses/local.ts';
import { configDirVariable } from '../harnesses/names.ts';
import { resolveAgentBinary } from '../sessions/group.ts';
import type { HistoryPorts } from './history.ts';
import type { UsagePorts } from './types.ts';
import { sqliteBinding } from '../storage/native.ts';

const withCode = (code: string) => Object.assign(new Error('claude did not answer'), { code });

/** Asks the user's own `claude` through the Agent SDK. The prompt never yields, so no turn runs; hooks are off and no MCP server starts. */
export function claudeUsageOver(query: typeof sdkQuery, resolve: (command: string | undefined, env: NodeJS.ProcessEnv) => string): UsagePorts['claudeUsage'] {
  return async ({ configDir, command, timeoutMs }) => {
    const env = configDir === undefined ? process.env : { ...process.env, [configDirVariable.claude]: configDir };
    let binary: string;
    try {
      binary = resolve(command, env);
    } catch {
      throw withCode('ENOENT');
    }
    async function* neverYields(): AsyncGenerator<never> {
      await new Promise<never>(() => {});
    }
    const started = query({ prompt: neverYields(), options: { cwd: homedir(), env, pathToClaudeCodeExecutable: binary, persistSession: false, settings: { disableAllHooks: true }, strictMcpConfig: true } });
    let timer: NodeJS.Timeout | undefined;
    const late = new Promise<never>((_, reject) => (timer = setTimeout(() => reject(withCode('ETIMEDOUT')), timeoutMs)));
    try {
      const [{ account }, usage] = await Promise.race([Promise.all([started.initializationResult(), started.usage_EXPERIMENTAL_MAY_CHANGE_DO_NOT_RELY_ON_THIS_API_YET({ skipBehaviors: true })]), late]);
      return { account, usage };
    } finally {
      clearTimeout(timer);
      started.close();
    }
  };
}

/** The ports on the real machine. The unit tests never use them; the gated integration test does. */
export const realUsagePorts: UsagePorts = {
  clock: realClock,
  claudeUsage: claudeUsageOver(sdkQuery, (command, env) => resolveAgentBinary('claude', command, env)),
  run: (command, args, { env, timeoutMs }) =>
    new Promise((resolve, reject) => {
      const child = execFile(command, args, { env, timeout: timeoutMs, maxBuffer: 4 * 1024 * 1024 }, (error, stdout) => {
        if (error === null) return resolve({ code: 0, stdout });
        const { code, killed } = error as NodeJS.ErrnoException & { killed?: boolean };
        if (typeof code === 'number') return resolve({ code, stdout });
        reject(Object.assign(new Error('the command did not run'), { code: killed ? 'ETIMEDOUT' : code }));
      });
      child.stdin?.end();
    }),
  spawnRpc(command, args, env) {
    const child = spawn(command, args, { env, stdio: ['pipe', 'pipe', 'ignore'], detached: true });
    return {
      send: (line) => void child.stdin.write(`${line}\n`),
      onLine(fn) {
        let pending = '';
        child.stdout.on('data', (chunk: Buffer) => {
          const lines = (pending + chunk.toString()).split('\n');
          pending = lines.pop() ?? '';
          lines.forEach(fn);
        });
      },
      onExit(fn) {
        child.on('error', fn);
        child.on('close', () => fn());
      },
      kill() {
        child.stdin.on('error', () => {});
        try {
          process.kill(-child.pid!, 'SIGTERM'); // the child leads its own group, so whatever it started ends with it
        } catch {
          // already gone
        }
      },
    };
  },
  localModels: (kind) => listLocalModels(kind),
};

/** The history's ports on the real machine. The unit tests use them over temporary folders. */
export const realHistoryPorts: Omit<HistoryPorts, 'clock'> = {
  files: {
    async list(root, suffix) {
      try {
        return (await readdir(root, { recursive: true })).filter((name) => name.endsWith(suffix)).map((name) => join(root, name));
      } catch (error) {
        if ((error as NodeJS.ErrnoException).code === 'ENOENT') return [];
        throw error;
      }
    },
    stat: async (path) => {
      const { size, mtimeMs } = await stat(path);
      return { size, mtimeMs };
    },
    async read(path, from) {
      const file = await open(path, 'r');
      try {
        const { size } = await file.stat();
        const buffer = Buffer.alloc(Math.max(0, size - from));
        const { bytesRead } = await file.read(buffer, 0, buffer.length, from);
        return buffer.subarray(0, bytesRead);
      } finally {
        await file.close();
      }
    },
  },
  openReadonly(file) {
    if (existsSync(file) === false) return undefined;
    const db = new Database(file, { readonly: true, fileMustExist: true, ...sqliteBinding });
    db.pragma('busy_timeout = 100');
    return {
      hasTable: (name) => db.prepare("select 1 from sqlite_master where type = 'table' and name = ?").get(name) !== undefined,
      rows: (sql) => db.prepare(sql).iterate() as Iterable<Record<string, unknown>>,
      close: () => void db.close(),
    };
  },
};
