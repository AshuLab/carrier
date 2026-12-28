import { parseArgs } from 'node:util';
import { slugPattern } from '../../config/extra-reviewer-key.ts';
import { engineConfigPathOf } from '../../config/places.ts';
import { efforts } from '../../config/schema.ts';
import { localKinds } from '../../harnesses/local.ts';
import { harnessNames } from '../../harnesses/names.ts';
import { roleSlots, roleFlagSuffixes, extraFlagSuffixes, skillFlagSuffixes, type RoleSlot } from '../wizard/roles.ts';

export const commandNames = ['init', 'doctor', 'schema', 'start', 'status', 'watch', 'stop', 'pause', 'resume', 'check', 'reload', 'restart', 'recover', 'chat', 'sessions-host', 'audio-host', 'call-host', 'server', 'web', 'usage', 'config'] as const;
export type CommandName = (typeof commandNames)[number];

export const usage = () => `Usage: carrier --config <path>          run the orchestrator
       carrier start --config <path>     run it in the background, without a terminal
       carrier init [flags]              guided setup: writes the config and checks it
       carrier doctor --config <path> [--json]   check the config and what this machine needs (--json: the checks as a JSON array on stdout, for the app)
       carrier schema                    print the JSON Schema of the config
       carrier status                    show once what the running Carrier is doing (exit 1: not running)
       carrier watch                     the live panel of the running Carrier; q leaves it running (exit 1: not running)
       carrier stop|pause|resume|check   stop Carrier, pause or resume intake, look at GitHub now
       carrier reload                    make the running Carrier read engine.json and providers.json again (exit 1: not running, or a file is wrong)
       carrier restart <owner/name>#<issue> [--author <option>] [--reviewer <option>] [--lead <option>] [--extra-reviewer-option "<key>=<option>"] [--from <ship|review|fix>] [--extra-rounds <K>]   resume a stopped epic on the options you choose; an issue that stopped in triage or refine goes on from there (reply on the issue first)
       carrier recover <owner/name>#<issue>   continue a running epic whose agent is not alive, from where it really is
       carrier chat --workspace <folder> [--agent <name>]   talk to an agent in a folder (starts the sessions service if needed)
       carrier chat --resume <id>        go on with a closed chat session, after the end of its transcript
       carrier chat --list [--archived]  list chat sessions (the archived ones with --archived)
       carrier chat --archive|--unarchive|--delete <id>   archive, unarchive or delete a chat session
       carrier chat --stop               stop the sessions service
       carrier sessions-host             run the sessions service in the foreground
       carrier audio-host                run the audio core (the speech models of this machine) in the foreground
       carrier call-host                 run the calls of phones in the foreground
       carrier server [--listen <host:port>]   run the server's remote connection in the foreground: one WebSocket port, behind a token, that joins a client to the engine's or the sessions service's socket (loopback or Tailscale addresses only; default 127.0.0.1:47770)
       carrier server start [--listen <host:port>]   the same as a detached run, which starts the sessions service when a client asks for it
       carrier server stop                 end it
       carrier server install [--listen <host:port|tailscale>] [--at-login]   start it when you log in and again if it crashes (a launchd job); "tailscale" waits for Tailscale and listens on its address; --at-login writes the job and starts nothing now
       carrier server uninstall            remove that job and end the server it started
       carrier server logs [-n <lines>] [-f]   the end of the server's log (50 lines), and with -f what it writes after
       carrier server block <device>       keep a device the server has seen out, by its name or id, even with the token (carrier server status lists them)
       carrier server allow <device>       let a blocked device connect again
       carrier server new-token            make a new token: whoever used the old one is out, and your own Tailscale devices stay
       carrier server status [--json] [--with-token]   whether it runs and where, the token file, what Tailscale says of this machine and the server code (a QR a phone scans); --with-token puts the token in the code
       carrier web [--port <number>]     open Carrier in the browser of this machine and keep it running until Ctrl+C (127.0.0.1 only, default port 47780); run again, it opens another tab
       carrier web --attached --port <number>   the same for the desktop app that starts it: opens nothing and ends with it
       carrier usage [--json] [--refresh] [--days <7|14|30>] [--provider <all|claude|codex|agy|local>] [--source <all|epic|chat|external>]   live quotas and what was used (starts the sessions service if needed)
       carrier config                    change a Carrier folder setting: one request as one line of JSON on standard input, the reply as one line on standard output (exit 1: refused, 2: not a request)
       carrier --version                 print the installed version

--config defaults to ${engineConfigPathOf()} (where init writes it) when that file exists.

restart: with no option flag it asks for each role in a terminal and keeps the current options without one. --author, --reviewer and --lead name an option
of the config here, not the <harness>:<model> of init. --extra-reviewer-option "<key>=<option>" does it for an extra reviewer by its key (the key carrier status shows); repeat it for several.
restart --from review or fix keeps the epic's review count, pull request and worktree and starts at that stage; ship (the default) starts over with the reviews reset.
restart --extra-rounds K, with --from review or fix, sets how many reviews an epic that stopped on the review limit gets from its current one (default: limits.maxReviews).

init flags (each one skips its question; --yes never asks):
  --repo <owner/name>            repeat for several repos
  --orchestrator-profile <forge:<agent>|gh>   the orchestrator's GitHub profile
  --<role>[-profile|-provider|-effort|-persona-name|-persona-prompt|-failover] <value>   for every role: ${roleSlots.join(', ')}
      --<role> <harness>:<model>              harness: ${harnessNames.join(', ')}
      --<role>-profile <forge:<agent>|gh>
      --<role>-provider <${localKinds.join('|')}>
      --<role>-effort <level>                 level: ${efforts.join(', ')}
      --<role>-persona-name <text>   --<role>-persona-prompt <text>
      --<role>-failover <account>[:<model>]   repeat for up to two steps, in order; the account is one of this Mac or providers.json
      --author-ship-skill <name>   --author-fix-skill <name>   the skill of a stage: a name, with a leading / or $ dropped (see docs/writing-a-skill.md)
      --reviewer-review-skill <name>   --reviewer-publish-skill <name|none>   likewise for the reviewer, and --lead-reviewer-review-skill, --lead-reviewer-publish-skill for the lead (none: the review skill publishes by itself)
  --extra-reviewer "<name>=<harness>:<model>"   create an extra reviewer (up to three); repeat it, the reviewers keep the order given
  --extra-reviewer-<field> "<name>=<value>"     set a field of the reviewer with that name (the name is everything before the first =, compared without regard to case)
      fields: profile <forge:<agent>|gh>, provider <${localKinds.join('|')}>, effort <level>, type <slug>, persona-name, persona-prompt, review-skill <name>, publish-skill <name|none>, failover <account>[:<model>] (repeat for up to two steps)
      a field no flag answers is asked, or takes its default under --yes
  --out <path>                   default is the --config default above
  --yes                          no questions (needs --repo); overwrite the output file; the author and the reviewer take the first of each agent found (claude for the author and codex for the reviewer when both exist)`;

/** What `--<role>`, `--<role>-profile` and the rest of a role's flags are, from the table of slots. */
const roleOptions = Object.fromEntries([
  ...roleSlots.flatMap((slot) => [...roleFlagSuffixes.map((suffix) => [`${slot}${suffix}`, { type: 'string' }]), [`${slot}-failover`, { type: 'string', multiple: true }]]),
  ...roleSlots.flatMap((slot) => skillFlagSuffixes[slot].map((suffix) => [`${slot}${suffix}`, { type: 'string' }])),
]) as { [Name in `${RoleSlot}${(typeof roleFlagSuffixes)[number]}`]: { readonly type: 'string' } } & { [Name in `${RoleSlot}-failover`]: { readonly type: 'string'; readonly multiple: true } } & {
  [Name in { [Slot in RoleSlot]: `${Slot}${(typeof skillFlagSuffixes)[Slot][number]}` }[RoleSlot]]: { readonly type: 'string' };
};

/** `--extra-reviewer` and one flag per field: each repeats, since each takes a reviewer's name before its value. */
const extraOptions = Object.fromEntries(['', ...extraFlagSuffixes].map((suffix) => [`extra-reviewer${suffix}`, { type: 'string', multiple: true }])) as {
  [Name in `extra-reviewer${'' | (typeof extraFlagSuffixes)[number]}`]: { readonly type: 'string'; readonly multiple: true };
};

const options = {
  ...roleOptions,
  ...extraOptions,
  config: { type: 'string' },
  listen: { type: 'string' },
  port: { type: 'string' },
  attached: { type: 'boolean' },
  follow: { type: 'boolean', short: 'f' },
  lines: { type: 'string', short: 'n' },
  repo: { type: 'string', multiple: true },
  'orchestrator-profile': { type: 'string' },
  lead: { type: 'string' },
  'extra-reviewer-option': { type: 'string', multiple: true },
  from: { type: 'string' },
  'extra-rounds': { type: 'string' },
  out: { type: 'string' },
  yes: { type: 'boolean' },
  json: { type: 'boolean' },
  'with-token': { type: 'boolean' },
  'at-login': { type: 'boolean' },
  list: { type: 'boolean' },
  stop: { type: 'boolean' },
  workspace: { type: 'string' },
  agent: { type: 'string' },
  resume: { type: 'string' },
  archived: { type: 'boolean' },
  archive: { type: 'string' },
  unarchive: { type: 'string' },
  delete: { type: 'string' },
  refresh: { type: 'boolean' },
  days: { type: 'string' },
  provider: { type: 'string' },
  source: { type: 'string' },
  help: { type: 'boolean', short: 'h' },
  version: { type: 'boolean', short: 'v' },
} as const;

export type Flags = ReturnType<typeof parseArgs<{ options: typeof options; allowPositionals: true }>>['values'];
/** The options `--extra-reviewer-option "<key>=<option>"` chose, by key; the key is everything before the first `=`. */
export function extraReviewerOptionsOf(values: string[] = []): { ok: true; options: Record<string, string> } | { ok: false; message: string } {
  const options: Record<string, string> = {};
  for (const value of values) {
    const at = value.indexOf('=');
    const [key, option] = [value.slice(0, at), value.slice(at + 1)];
    if (at < 0 || !slugPattern.test(key) || option === '') return { ok: false, message: `--extra-reviewer-option takes "<key>=<option>", and "${value}" is not one` };
    if (Object.hasOwn(options, key)) return { ok: false, message: `--extra-reviewer-option names ${key} twice` };
    options[key] = option;
  }
  return { ok: true, options };
}

/** What `restart` and `recover` act on, from `owner/name#N`. */
export type EpicTarget = { repo: string; issue: number };
export type ServerAction = 'start' | 'stop' | 'status' | 'install' | 'uninstall' | 'logs' | 'new-token' | 'block' | 'allow';
export type Parsed = { ok: true; command: CommandName | undefined; flags: Flags; target?: EpicTarget; action?: ServerAction; device?: string } | { ok: false; message: string };

const resumeStages: string[] = ['ship', 'review', 'fix'];
const targetPattern = /^([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)#([1-9]\d*)$/;

/** The command line as data: no process exit, no output. A bad flag or an unknown command is `ok: false` with what to say. */
export function parseCli(argv: string[]): Parsed {
  let parsed;
  try {
    parsed = parseArgs({ args: argv, allowPositionals: true, options });
  } catch (error) {
    return { ok: false, message: error instanceof Error ? error.message : String(error) };
  }
  const [command, ...extra] = parsed.positionals;
  if (command === 'restart' || command === 'recover') {
    const match = extra.length === 1 ? targetPattern.exec(extra[0]!) : null;
    const repo = match?.[1];
    if (!match || repo!.split('/').some((part) => part === '.' || part === '..') || !Number.isSafeInteger(Number(match[2]))) return { ok: false, message: `${command} takes one epic as owner/name#N, for example AshuLab/carrier#12` };
    if (command === 'restart' && parsed.values.from !== undefined && !resumeStages.includes(parsed.values.from)) return { ok: false, message: `--from takes ${resumeStages.join(', ')}` };
    const rounds = parsed.values['extra-rounds'];
    if (command === 'restart' && rounds !== undefined && !/^[1-9]\d{0,8}$/.test(rounds)) return { ok: false, message: '--extra-rounds takes a positive whole number' };
    const extras = command === 'restart' ? extraReviewerOptionsOf(parsed.values['extra-reviewer-option']) : { ok: true as const };
    if (!extras.ok) return extras;
    return { ok: true, command, flags: parsed.values, target: { repo: repo!, issue: Number(match[2]) } };
  }
  if (command === 'server' && extra.length === 1 && (['start', 'stop', 'status', 'install', 'uninstall', 'logs', 'new-token'] as string[]).includes(extra[0]!)) return { ok: true, command, flags: parsed.values, action: extra[0] as ServerAction };
  if (command === 'server' && (extra[0] === 'block' || extra[0] === 'allow')) {
    return extra.length === 2 ? { ok: true, command, flags: parsed.values, action: extra[0], device: extra[1] } : { ok: false, message: `server ${extra[0]} takes one device, by its name or id (quote a name with spaces)` };
  }
  if (extra.length > 0 || (command !== undefined && !(commandNames as readonly string[]).includes(command))) return { ok: false, message: `Unknown command: ${parsed.positionals.join(' ')}` };
  return { ok: true, command: command as CommandName | undefined, flags: parsed.values };
}
