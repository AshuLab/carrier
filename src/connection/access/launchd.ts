import { execFile } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';

/** The job of `carrier server` in the user's launchd: it starts when the person logs in and again if it crashes. */
export const agentLabel = 'dev.ashulab.carrier.server';

/** Runs `launchctl` with these arguments and gives what it printed; rejects when it fails. */
export type Launchctl = (args: string[]) => Promise<string | void>;

const launchctl: Launchctl = (args) =>
  new Promise((resolve, reject) => {
    execFile('/bin/launchctl', args, { timeout: 10_000, encoding: 'utf8' }, (error, stdout) => (error === null ? resolve(stdout) : reject(error)));
  });

export const agentDirectory = (home = homedir()): string => join(home, 'Library', 'LaunchAgents');

export type AgentSpec = {
  /** The program and its arguments: node, the script and `server --listen …`. */
  program: string[];
  environment: Record<string, string>;
  logPath: string;
};

const escape = (text: string): string => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/**
 * The property list launchd reads. It keeps the server alive only after a crash (`SuccessfulExit` false): `carrier server stop` ends it with a clean exit, and that stays stopped until the next login
 * or `carrier server start`, instead of being started again at once.
 */
export function agentPlist({ program, environment, logPath }: AgentSpec): string {
  const lines = (items: string[]) => items.map((item) => `    <string>${escape(item)}</string>`).join('\n');
  const variables = Object.entries(environment).map(([name, value]) => `    <key>${escape(name)}</key>\n    <string>${escape(value)}</string>`).join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${agentLabel}</string>
  <key>ProgramArguments</key>
  <array>
${lines(program)}
  </array>
  <key>EnvironmentVariables</key>
  <dict>
${variables}
  </dict>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key>
    <false/>
  </dict>
  <key>ProcessType</key>
  <string>Background</string>
  <key>StandardOutPath</key>
  <string>${escape(logPath)}</string>
  <key>StandardErrorPath</key>
  <string>${escape(logPath)}</string>
</dict>
</plist>
`;
}

export type AgentPlace = { directory?: string; uid?: number; run?: Launchctl };

const plistPath = (directory: string) => join(directory, `${agentLabel}.plist`);
const domain = (uid: number) => `gui/${uid}`;

/** Whether the job's file is there, and whether launchd has it loaded. */
export async function agentState({ directory = agentDirectory(), uid = process.getuid?.() ?? 0, run = launchctl }: AgentPlace = {}): Promise<{ installed: boolean; loaded: boolean }> {
  const installed = existsSync(plistPath(directory));
  if (installed === false) return { installed, loaded: false };
  try {
    await run(['print', `${domain(uid)}/${agentLabel}`]);
    return { installed, loaded: true };
  } catch {
    return { installed, loaded: false };
  }
}

const unescape = (text: string): string => text.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&');

/** What the installed job runs and with which variables, read back from its file (`agentPlist` writes it); undefined when there is no job. */
export function agentJob({ directory = agentDirectory() }: { directory?: string } = {}): { program: string[]; environment: Record<string, string> } | undefined {
  let text: string;
  try {
    text = readFileSync(plistPath(directory), 'utf8');
  } catch {
    return undefined;
  }
  const programBlock = /<key>ProgramArguments<\/key>\s*<array>([\s\S]*?)<\/array>/.exec(text)?.[1] ?? '';
  const program = [...programBlock.matchAll(/<string>([^<]*)<\/string>/g)].map((match) => unescape(match[1]!));
  const environmentBlock = /<key>EnvironmentVariables<\/key>\s*<dict>([\s\S]*?)<\/dict>/.exec(text)?.[1] ?? '';
  const environment = Object.fromEntries([...environmentBlock.matchAll(/<key>([^<]*)<\/key>\s*<string>([^<]*)<\/string>/g)].map((match) => [unescape(match[1]!), unescape(match[2]!)]));
  return { program, environment };
}

/** Where the installed job listens (its `--listen`), or undefined. */
export function agentListen(place: { directory?: string } = {}): string | undefined {
  const program = agentJob(place)?.program ?? [];
  const at = program.indexOf('--listen');
  return at < 0 ? undefined : program[at + 1];
}

/** The process launchd is running for the job, from `launchctl print`; undefined when the job is not loaded or has none running. */
export async function agentPid({ uid = process.getuid?.() ?? 0, run = launchctl }: AgentPlace = {}): Promise<number | undefined> {
  try {
    const match = /\bpid = (\d+)/.exec(String((await run(['print', `${domain(uid)}/${agentLabel}`])) ?? ''));
    return match === null ? undefined : Number(match[1]);
  } catch {
    return undefined;
  }
}

/**
 * Writes the job and loads it, replacing a job that was loaded, so a new address takes hold at once. launchd starts the server as it loads it.
 * With `load` false it is written and unloaded and not loaded again: launchd reads it at the next login, and nothing starts now.
 */
export async function installAgent(
  spec: AgentSpec,
  { directory = agentDirectory(), uid = process.getuid?.() ?? 0, run = launchctl }: AgentPlace = {},
  { load = true }: { load?: boolean } = {},
): Promise<void> {
  const file = plistPath(directory);
  mkdirSync(dirname(file), { recursive: true });
  mkdirSync(dirname(spec.logPath), { recursive: true, mode: 0o700 });
  writeFileSync(file, agentPlist(spec), { mode: 0o644 });
  await run(['bootout', `${domain(uid)}/${agentLabel}`]).catch(() => {}); // not loaded is the usual case
  if (load) await run(['bootstrap', domain(uid), file]);
}

/** Loads the job that is already installed (starting the server) and does nothing to its file. */
export async function loadAgent({ directory = agentDirectory(), uid = process.getuid?.() ?? 0, run = launchctl }: AgentPlace = {}): Promise<void> {
  await run(['bootout', `${domain(uid)}/${agentLabel}`]).catch(() => {});
  await run(['bootstrap', domain(uid), plistPath(directory)]);
}

/** Unloads the job, which ends the server it started, and deletes its file; nothing to do for one that is not there. */
export async function uninstallAgent({ directory = agentDirectory(), uid = process.getuid?.() ?? 0, run = launchctl }: AgentPlace = {}): Promise<boolean> {
  const file = plistPath(directory);
  const was = existsSync(file);
  await run(['bootout', `${domain(uid)}/${agentLabel}`]).catch(() => {});
  rmSync(file, { force: true });
  return was;
}
