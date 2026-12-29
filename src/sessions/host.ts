import { join } from 'node:path';
import { createScopedLogger, type LogLevel } from '@ashulab/universal-logger';
import { carrierHome, serverIdPathOf, sessionsPlacesOf } from '../config/places.ts';
import { readServerId, serverId } from '../connection/access/identity.ts';
import { installFileLogging } from '../logging/logger.ts';
import { realClock, type Clock } from '../orchestration/clock.ts';
import { acquireLock } from '../storage/lock.ts';
import { listLocalModels, localContext } from '../harnesses/local.ts';
import { chatAgentsOf } from './account.ts';
import { createAllowedHosts } from './allowed-hosts.ts';
import { createOtherHosts } from './other-hosts.ts';
import { type ConnectHost, hostConnector } from './remote-host.ts';
import { createAttachmentUploads } from './attachment-uploads.ts';
import { sweepPending } from './attachments.ts';
import { chatHarnessNames } from '../harnesses/names.ts';
import { acpAgents, acpChatRunner } from './acp.ts';
import { agyChatRunner } from './agy.ts';
import { claudeChatRunner } from './claude.ts';
import { codexChatRunner } from './codex.ts';
import { sessionsConfigProblem, editSessionsSettings, getSessionsSettings, readSessionsConfig, type SessionsSettings } from './config.ts';
import { getProjectIconImage, hostInfo, listDirectory, listProjects } from './browse.ts';
import { projectEdits } from './project-edits.ts';
import { createDisk, measureWithDu, type Measure } from './disk.ts';
import { realGit, retryingOnLock, type Git } from './git.ts';
import { realShell, type Shell } from './shell.ts';
import { createProjects, ghBranches, ghLogin, ghRepos, ghToken, type GithubRepos } from './projects.ts';
import { ghPullRequests, type PullRequests } from './pull-requests.ts';
import { openSessionsDatabase } from './db.ts';
import { engineRequests } from './engine-requests.ts';
import { providersRequests } from './providers-requests.ts';
import { skillRequests } from './skill-requests.ts';
import { idleExit } from './idle.ts';
import { mcpTools } from './mcp/tools.ts';
import { McpSessionRegistry, startMcpServer, type McpServer } from './mcp.ts';
import { startSessionsServer } from './server.ts';
import { realTextGenerator, type TextGenerator } from './text-generator.ts';
import { realMachine, type Machine } from '../doctor/detect.ts';
import { binaryFound, createSessions, IDLE_CLOSE_MS, type LiveSessionsDeps, type LiveSettings } from './sessions.ts';
import { realProcesses, sweepDeadHost, type Processes } from './sweep.ts';
import { createUsage, type UsageDeps } from '../usage/service.ts';
import { realHistoryPorts, realUsagePorts } from '../usage/real.ts';

const HOUR_MS = 3_600_000;

export class HostBusy extends Error {}
/** `sessions.json` cannot be read or does not match its schema; the message names the file and each key. */
export class SessionsConfigInvalid extends Error {}

/** What touches the outside world, replaceable so a test runs the whole host without installing logging or ending the process. */
export interface SessionsHostDeps {
  installLogging: (file: string, level: LogLevel) => void;
  clock: Clock;
  /** Called once the host has closed everything. */
  exit: (code: number) => void;
  idleMs?: number;
  /** Whether SIGINT, SIGTERM and SIGHUP end the host. */
  signals: boolean;
  /** Registers what runs when an exception reaches the top, so the agents are closed before the host exits; with signals, and none given, it is `process.on('uncaughtException')`. */
  onCrash?: (handler: (error: unknown) => void) => void;
  /** The runner of each harness. */
  runners: LiveSessionsDeps['runners'];
  env: NodeJS.ProcessEnv;
  git: Git;
  /** How the service reaches another host. */
  connectHost: ConnectHost;
  /** What runs a project's actions. */
  shell: Shell;
  /** How many bytes a folder takes, for the projects' sizes. */
  measure: Measure;
  /** The token of the person's `gh` login, for the clones. */
  token: () => Promise<string>;
  /** The person's GitHub repositories and login, for the list. */
  github: GithubRepos;
  /** The pull requests of the sessions, read with the same login; a test that says nothing has none. */
  pulls?: PullRequests;
  binaryFound: LiveSessionsDeps['binaryFound'];
  machine: Machine;
  /** The process table and the kill the start-up sweep uses. */
  processes: Processes;
  /** Starts the sessions MCP's loopback server. */
  startMcp: typeof startMcpServer;
  localModels?: LiveSessionsDeps['localModels'];
  /** What writes a session's title: the generator `providers.json` names, unless a test replaces it. */
  textGenerator: TextGenerator;
  /** What the `usage` request touches on the machine; the real ports unless a test replaces them (the clock is the host's). */
  usage: Pick<UsageDeps, 'ports' | 'history'>;
}

const realGithub = ({ githubCallTimeoutSeconds }: SessionsSettings): GithubRepos => ({
  repos: (page) => ghRepos(page, githubCallTimeoutSeconds * 1000),
  login: () => ghLogin(githubCallTimeoutSeconds * 1000),
  branches: (repo) => ghBranches(repo, githubCallTimeoutSeconds * 1000),
});

const realDeps = (settings: SessionsSettings): SessionsHostDeps => ({ installLogging: installFileLogging, clock: realClock, exit: process.exit, signals: true, runners: { claude: claudeChatRunner(), codex: codexChatRunner(), agy: agyChatRunner(), ...Object.fromEntries(chatHarnessNames.map((name) => [name, acpChatRunner(acpAgents[name])])) }, env: process.env, git: retryingOnLock(realGit), connectHost: hostConnector(), shell: realShell, measure: measureWithDu, token: ghToken, github: realGithub(settings), pulls: ghPullRequests(settings.githubCallTimeoutSeconds * 1000), binaryFound, machine: realMachine, processes: realProcesses, startMcp: startMcpServer, usage: { ports: realUsagePorts, history: realHistoryPorts }, textGenerator: realTextGenerator(), localModels: { list: listLocalModels, context: localContext } });

/**
 * Runs the sessions service from the Carrier folder alone (`CARRIER_HOME`, else `~/.carrier`): its own lock, database and socket under
 * `sessions/state/` and its log under `sessions/logs/`, sharing nothing with the engine. Its settings are `sessions.json`'s, read at start (the
 * projects folder again at each request, the session ages at each `list` and at each hourly pass); a file that is wrong at start throws
 * SessionsConfigInvalid before anything is created. Throws HostBusy when another host holds the lock. Resolves once the socket answers and
 * the first pass of the session clock is done; the returned `stop()` is the one shutdown (`stop` request, idle exit, signals), and it
 * waits for a pass in flight.
 */
export async function startSessionsHost(overrides: Partial<SessionsHostDeps> = {}) {
  const loaded = readSessionsConfig();
  if (loaded.ok === false) throw new SessionsConfigInvalid(sessionsConfigProblem(carrierHome(), loaded.errors));
  const { settings } = loaded;
  const deps = { ...realDeps(settings), ...overrides };
  const stateDir = sessionsPlacesOf().state;
  const lock = acquireLock(stateDir);
  if (!lock.ok) throw new HostBusy(`Another sessions service is already running on ${sessionsPlacesOf().dir}`);
  deps.installLogging(join(sessionsPlacesOf().logs, 'sessions-host.log'), settings.logLevel);
  const log = createScopedLogger('sessions');
  const db = openSessionsDatabase(join(stateDir, 'sessions.db'));
  await sweepDeadHost(db, deps.processes); // the lock is ours, so any recorded process belongs to a host that died
  let closeServer = () => {};
  let mcpServer: McpServer | undefined;
  const mcpRegistry = new McpSessionRegistry(deps.clock);
  let idle: ReturnType<typeof idleExit> | undefined;
  // `list` says from the ages in sessions.json, read fresh; a wrong file keeps the last ages that were good.
  let ages: LiveSettings = settings;
  const currentAges = () => {
    const current = readSessionsConfig();
    if (current.ok) ages = current.settings;
    return ages;
  };
  const usage = createUsage({ ports: { ...deps.usage.ports, clock: deps.clock }, history: deps.usage.history, db, folder: carrierHome(), agents: () => chatAgentsOf(settings.agents), env: deps.env });
  const allowedHosts = createAllowedHosts({ folder: carrierHome(), connect: deps.connectHost });
  const otherHosts = createOtherHosts({ clock: deps.clock, allowed: allowedHosts.read, connect: deps.connectHost, ownId: () => readServerId(serverIdPathOf(carrierHome())) });
  const disk = createDisk({ db, clock: deps.clock, git: deps.git, measure: deps.measure });
  const projects = createProjects({ git: deps.git, token: deps.token, github: deps.github, clock: deps.clock, onCloneChange: () => idle?.recheck(), onProjectsChange: () => sessions.changes.projectsChanged() });
  // the last value read, not the file: a conversation names its session several times a second (`list` and the clock pass read the file)
  const idleCloseMs = () => (ages.idleCloseMinutes === undefined ? IDLE_CLOSE_MS : ages.idleCloseMinutes * 60_000);
  const sessions = createSessions({ db, otherHosts, serverId: () => serverId(serverIdPathOf(carrierHome())), agents: () => chatAgentsOf(settings.agents), idleCloseMs, clock: deps.clock, runners: deps.runners, env: deps.env, git: deps.git, shell: deps.shell, projects, binaryFound: deps.binaryFound, machine: deps.machine, ages: currentAges, pulls: deps.pulls, textGenerator: deps.textGenerator, localModels: deps.localModels, onLiveChange: () => idle?.recheck(), mcp: { registry: mcpRegistry, url: () => mcpServer?.url, tools: mcpTools.map((tool) => tool.name) } });
  allowedHosts.onChange(() => sessions.hostsChanged()); // a removed permission ends the waits, a new token is tried at once
  // What `engine.json` says depends on `providers.json` and `projects.json` too (the accounts and the projects the engine checks it against), so a write of any of the three tells the connections that subscribed to the engine config (ADR 0097); the hub tells each one only when the revision moved.
  const engineConfigWritten = () => sessions.changes.engineConfigChanged();
  // Each change of `projects.json` made through the host says so to the connections that subscribed to the projects once it is written (ADR 0081); a refused one wrote nothing, and one that changes nothing the app reads says nothing.
  const notifyingEdits = Object.fromEntries(
    Object.entries(projectEdits).map(([name, edit]) => [
      name,
      (request: never) => {
        const done = (edit as (request: never) => unknown)(request);
        sessions.changes.projectsChanged();
        sessions.changes.engineConfigChanged();
        return done;
      },
    ]),
  ) as typeof projectEdits;
  // The clock's pass, at start and every hour while the host runs; the ages are read from sessions.json each time, and a wrong file skips the pass.
  let cancelPass = () => {};
  let stopped = false;
  let passInFlight: Promise<void> = Promise.resolve();
  const runPass = async () => {
    sweepPending(deps.clock.now(), undefined, sessions.draftAttachmentIds());
    try {
      const current = readSessionsConfig();
      if (current.ok) {
        ages = current.settings;
        await sessions.applyClock(current.settings);
      } else log.error('the session lifecycle pass was skipped', new Error(sessionsConfigProblem(carrierHome(), current.errors)));
    } catch (error) {
      log.error('the session lifecycle pass failed', error);
    }
  };
  const clockPass = async () => {
    if (stopped) return;
    passInFlight = runPass();
    await passInFlight;
    if (!stopped) cancelPass = deps.clock.after(HOUR_MS, clockPass);
  };
  const close = () => {
    stopped = true;
    idle?.stop();
    cancelPass();
    closeServer();
    mcpRegistry.revokeAll();
    mcpServer?.close().catch((error) => log.error('closing the sessions MCP failed', error));
    db.$client.close();
    lock.release();
  };
  let stopping: Promise<void> | undefined;
  const stop = (code = 0) =>
    (stopping ??= (async () => {
      stopped = true;
      await sessions.closeAll(); // also tells the pass in flight to leave the next session alone
      await projects.stop();
      disk.stop();
      await passInFlight; // so the database is not closed under a worktree that is half removed
      close();
      log.info('sessions service stopped');
      deps.exit(code);
    })());
  idle = idleExit({ clock: deps.clock, afterMs: deps.idleMs, live: () => sessions.liveCount() + projects.cloningCount(), exit: stop });
  // The MCP is up before the socket answers; one that cannot bind leaves the host without it, and each session says so.
  try {
    mcpServer = await deps.startMcp({ registry: mcpRegistry, sessions: sessions.mcpView, tools: mcpTools });
  } catch (error) {
    log.error('the sessions MCP could not start; sessions open without it', error);
  }
  sessions.wakePending(); // after the MCP, so a creator it reopens gets Carrier's tools
  try {
    const clients = {
      joined: () => void idle?.joined(),
      left: () => void idle?.left(),
    };
    closeServer = (await startSessionsServer({ stateDir, startedAt: deps.clock.now(), changes: sessions.changes, uploads: createAttachmentUploads(), controls: { ...sessions, ...usage, ...allowedHosts.requests, listProjectDisk: disk.listProjectDisk, hostInfo, listProjects: () => listProjects(deps.git), listDirectory, getProjectIconImage, cloneProject: projects.cloneProject, listProjectClones: projects.listProjectClones, dismissClone: projects.dismissClone, newProject: projects.newProject, githubRepos: projects.githubRepos, repoBranches: projects.repoBranches, getSessionsSettings: () => getSessionsSettings(), editSessionsSettings: ({ changes }) => editSessionsSettings(changes), ...providersRequests(carrierHome(), () => {
        sessions.changes.offersChanged();
        engineConfigWritten();
      }), ...engineRequests(carrierHome(), undefined, engineConfigWritten), ...skillRequests(carrierHome(), undefined, undefined, engineConfigWritten), ...notifyingEdits }, stop, clients })).close;
  } catch (error) {
    await sessions.closeAll();
    close();
    throw error;
  }
  if (deps.signals) for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) process.on(signal, () => void stop());
  // Node would end at once, and the agents are in their own process groups: they would run on until the next host sweeps them.
  const onCrash = deps.onCrash ?? (deps.signals ? (handler: (error: unknown) => void) => void process.on('uncaughtException', handler) : undefined);
  onCrash?.((error) => {
    log.error('the sessions service crashed; closing its sessions before it exits', error);
    setTimeout(() => deps.exit(1), 10_000).unref(); // a stop that hangs still ends the process
    stop(1).catch((failure) => {
      log.error('stopping the sessions service after a crash failed', failure);
      deps.exit(1);
    });
  });
  await clockPass();
  log.info('sessions service started', { folder: carrierHome() });
  return { stop };
}
