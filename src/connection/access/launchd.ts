import { execFile } from 'node:child_process';
import { existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';

/** The job of `carrier server` in the user's launchd: it starts when the person logs in and again if it crashes. */
export const agentLabel = 'dev.ashulab.carrier.server';

export type Launchctl = (args: string[]) => Promise<void>;

const launchctl: Launchctl = (args) =>
  new Promise((resolve, reject) => {
    execFile('/bin/launchctl', args, { timeout: 10_000 }, (error) => (error === null ? resolve() : reject(error)));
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

/** Writes the job and loads it, replacing a job that was loaded, so a new address takes hold at once. launchd starts the server as it loads it. */
export async function installAgent(spec: AgentSpec, { directory = agentDirectory(), uid = process.getuid?.() ?? 0, run = launchctl }: AgentPlace = {}): Promise<void> {
  const file = plistPath(directory);
  mkdirSync(dirname(file), { recursive: true });
  mkdirSync(dirname(spec.logPath), { recursive: true, mode: 0o700 });
  writeFileSync(file, agentPlist(spec), { mode: 0o644 });
  await run(['bootout', `${domain(uid)}/${agentLabel}`]).catch(() => {}); // not loaded is the usual case
  await run(['bootstrap', domain(uid), file]);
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
