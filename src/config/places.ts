import { homedir } from 'node:os';
import { join } from 'node:path';

// Every path inside the Carrier folder is computed here and nowhere else (ADR 0034).
// The top holds only the files a person edits; each process owns one subfolder, split inside by lifecycle.

export const expandHome = (path: string) => (path === '~' || path.startsWith('~/') ? join(homedir(), path.slice(1)) : path);

/** Carrier's home: `CARRIER_HOME`, else `~/.carrier`. */
export const carrierHome = () => process.env.CARRIER_HOME || join(homedir(), '.carrier');

/** The engine's config, `<folder>/engine.json`: where `carrier init` writes it and where `carrier` looks when there is no `--config`. */
export const engineConfigPathOf = (folder = carrierHome()) => join(folder, 'engine.json');

/** The sessions service's settings, `<folder>/sessions.json`; optional. */
export const sessionsConfigPathOf = (folder = carrierHome()) => join(folder, 'sessions.json');

/** What the server's front door (`carrier server`) keeps in the Carrier folder: the token a client presents, readable by the user only, and the server's own id; both are created on first use. */
export const serverTokenPathOf = (folder = carrierHome()) => join(folder, 'server.token');
export const serverIdPathOf = (folder = carrierHome()) => join(folder, 'server.id');
/** The front door's log. */
/** What a running `carrier server` says of itself (pid, address, start): written when it listens, removed when it stops. */
export const serverStatePathOf = (folder = carrierHome()) => join(folder, 'server', 'server.json');
/** The devices a running server saw, which it writes, and the ones kept out, which `carrier server block|allow` write (ADR 0109). */
export const serverDevicesPathOf = (folder = carrierHome()) => join(folder, 'server', 'devices.json');
export const serverBlockedPathOf = (folder = carrierHome()) => join(folder, 'server', 'blocked.json');
export const serverLogPathOf = (folder = carrierHome()) => join(folder, 'server', 'logs', 'server.log');

/** The port and the key of a running `carrier web`, readable by the user only, which a second one reads to open a tab of it; and its log. */
export const webStatePathOf = (folder = carrierHome()) => join(folder, 'web', 'web.json');
/** The other machines `carrier web` uses, with their tokens: readable by the user only. */
export const webHostsPathOf = (folder = carrierHome()) => join(folder, 'web', 'hosts.json');
/** What was dictated in the page, with its text, and the counters of it, which hold none: this client's own, apart from the Mac app's. */
export const webDictationPathsOf = (folder = carrierHome()) => ({ history: join(folder, 'web', 'dictations.jsonl'), statistics: join(folder, 'web', 'dictation-statistics.json'), audio: join(folder, 'web', 'dictation-audio') });
export const webLogPathOf = (folder = carrierHome()) => join(folder, 'web', 'logs', 'web.log');
/** What the desktop app keeps: its own files (the browser inside it, with the page's preferences), the port of its page, the log of the `carrier web` it runs and the copies of the Carrier it brings, one for each version. */
export const desktopPathsOf = (folder = carrierHome()) => ({ browser: join(folder, 'desktop', 'browser'), port: join(folder, 'desktop', 'port'), log: join(folder, 'desktop', 'logs', 'web.log'), programs: join(folder, 'desktop', 'programs') });

/** The accounts both processes read, `<folder>/providers.json` (ADR 0020). */
export const providersPathOf = (folder = carrierHome()) => join(folder, 'providers.json');

/** The person's projects, `<folder>/projects.json`, read by the app and the sessions service and written by both (ADR 0041). */
export const projectsPathOf = (folder = carrierHome()) => join(folder, 'projects.json');

/** The default projects folder, `<folder>/projects`: where a clone or a new project goes unless `projectsFolder` of `sessions.json` says otherwise. Owned by neither process (ADR 0062). */
export const projectsFolderOf = (folder = carrierHome()) => join(folder, 'projects');

/** Where the engine keeps what it owns. Only the engine writes in `dir`. */
export type EnginePlaces = {
  /** `<folder>/engine`. */
  dir: string;
  /** The database, the control socket, the lock, the execution results and `forge-cwd/<owner>/<name>`. */
  state: string;
  /** `<state>/control.sock`. */
  socket: string;
  /** `<state>/carrier.db`. */
  db: string;
  /** `orchestrator.log`, `executions/<executionId>/` and the start logs. */
  logs: string;
  /** The review checkouts. */
  reviews: string;
  /** An epic's worktree, which the engine cuts from the project's clone: `epic-<n>/<repo>` (ADR 0062). */
  worktrees: string;
};

/** The control socket in an engine state folder; the server opens it from the folder it is given. */
export const controlSocketIn = (state: string) => join(state, 'control.sock');

export function enginePlacesOf(folder: string): EnginePlaces {
  const dir = join(folder, 'engine');
  const state = join(dir, 'state');
  return { dir, state, socket: controlSocketIn(state), db: join(state, 'carrier.db'), logs: join(dir, 'logs'), reviews: join(dir, 'reviews'), worktrees: join(dir, 'worktrees') };
}

/** The sessions socket in a sessions state folder; the service opens it from the folder it is given. */
export const sessionsSocketIn = (state: string) => join(state, 'sessions.sock');

/** Where the sessions service keeps what it owns. Only the sessions service writes in `dir`, except the app's copies of attached files. */
export type SessionsPlaces = {
  /** `<folder>/sessions`. */
  dir: string;
  /** `sessions.db`, `sessions.sock` and the lock. */
  state: string;
  /** `<state>/allowed-hosts.json`: the other hosts this server may use, their tokens included, readable by the user only (ADR 0126). */
  allowedHosts: string;
  /** `<state>/sessions.sock`. */
  socket: string;
  logs: string;
  /** Session worktrees: `<owner>/<repo>/<name>`. */
  worktrees: string;
  /** The folders of scratch sessions, one a session (ADR 0105): `<uuid>`. Never a project. */
  scratch: string;
  /** The folders of voice calls, one a call: `<uuid>`. Never a project, and apart from the scratch ones because they live by an age of their own (ADR 0115). */
  calls: string;
  /** The app's copies of dropped files not sent yet: `<id>/<name>`, swept after a day. */
  pending: string;
  /** What belongs to one session and goes with it: `<session>/attachments/<id>/<name>`. */
  data: string;
  /** The images the projects' icons name (`icon.image` of `projects.json`): `<uuid>.png` or `<uuid>.jpg`, written and deleted only by the sessions service. */
  icons: string;
};

export function sessionsPlacesOf(folder = carrierHome()): SessionsPlaces {
  const dir = join(folder, 'sessions');
  const state = join(dir, 'state');
  return { dir, state, allowedHosts: join(state, 'allowed-hosts.json'), socket: sessionsSocketIn(state), logs: join(dir, 'logs'), worktrees: join(dir, 'worktrees'), scratch: join(dir, 'scratch'), calls: join(dir, 'calls'), pending: join(dir, 'pending'), data: join(dir, 'data'), icons: join(dir, 'project-icons') };
}

/** Where the audio core keeps what it owns. The Mac app reads whether a model is there, and nothing else but the core writes in `dir`. */
export type AudioPlaces = {
  /** `<folder>/audio`. */
  dir: string;
  /** `audio.sock` and the lock. */
  state: string;
  socket: string;
  logs: string;
  /** One folder a model: `<model>`, with `complete` in it once it is whole and checked. */
  models: string;
};

/** Where the call service, which holds the calls of phones, keeps its socket, its lock, its log and what was chosen for those calls. */
export function callPlacesOf(folder = carrierHome()) {
  const dir = join(folder, 'call');
  const state = join(dir, 'state');
  return { dir, state, socket: join(state, 'call.sock'), logs: join(dir, 'logs'), settings: join(dir, 'settings.json') };
}

export function audioPlacesOf(folder = carrierHome()): AudioPlaces {
  const dir = join(folder, 'audio');
  const state = join(dir, 'state');
  return { dir, state, socket: join(state, 'audio.sock'), logs: join(dir, 'logs'), models: join(dir, 'models') };
}
