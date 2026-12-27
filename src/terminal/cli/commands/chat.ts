import { createInterface } from 'node:readline';
import { join, resolve } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import type { EventEmitter } from 'node:events';
import type { Readable } from 'node:stream';
import { sessionsPlacesOf } from '../../../config/places.ts';
import { CliError } from '../cli-error.ts';
import { type Hello } from '../../../protocol/messages.ts';
import { connectControl, ControlUnreachable, protocolMismatch, type CarrierClient } from '../control-client.ts';
import { startDetached } from '../detached.ts';
import { socketGone } from './control.ts';

/** A client on the sessions service's socket; null when no host answers. `timeoutMs` bounds the hello and each request (5 s when left out). */
async function connectHost(path: string, timeoutMs?: number, anyProtocol = false): Promise<CarrierClient<Hello> | null> {
  try {
    return await connectControl<Hello>(path, { timeoutMs, ...(anyProtocol && { anyProtocol }) });
  } catch (error) {
    if (error instanceof ControlUnreachable === false) throw error;
    if (error.reason === 'not-running') return null;
    if (error.reason === 'incompatible') throw new CliError(2, protocolMismatch(error, 'sessions service', 'carrier chat --stop'));
    throw new CliError(1, `The sessions service does not answer on ${path}`);
  }
}

export const POLL_MS = 200;
/** How often a chat at the prompt asks after its session: well under half of the host's idle close, which names a session by a request about it. */
export const KEEP_MS = 20_000;

/** The sessions service's client, started on demand. */
export async function hostClient(socketPath: string, start: typeof startDetached, timeoutMs?: number): Promise<CarrierClient<Hello>> {
  const client = await connectHost(socketPath, timeoutMs);
  if (client !== null) return client;
  await start({ label: 'The sessions service', args: ['sessions-host'], socketPath, logPath: join(sessionsPlacesOf().logs, 'start.log') });
  const started = await connectHost(socketPath, timeoutMs);
  if (started === null) throw new CliError(1, 'The sessions service stopped answering right after it started');
  return started;
}

type Option = { id: string; label: string; values: { id: string; label: string }[]; current: string };
type Approval = { approvalId: string; tool: string; arg?: string; choices: { id: string; label: string; allow: boolean }[]; questions?: { question: string }[] };
type Reply = { events: Record<string, any>[]; cursor: number; streaming: { id: number; from: number; text: string }; options: Option[]; approvals: Approval[] };

const HISTORY_EVENTS = 20;

/** How long ago, in the largest whole unit. */
const ageOf = (ms: number) => {
  const minutes = Math.floor(Math.max(ms, 0) / 60_000);
  if (minutes < 1) return 'just now';
  if (minutes < 60) return `${minutes}m ago`;
  if (minutes < 24 * 60) return `${Math.floor(minutes / 60)}h ago`;
  return `${Math.floor(minutes / (24 * 60))}d ago`;
};

const describeOption = (o: Option) => `${o.label} (${o.id}): ${o.current}\n    offers: ${o.values.map((v) => v.id).join(', ')}\n`;

/** What came back from a session this chat created or a provider run it started, in a line (English, like the rest of this client: it has no copy of its own). */
const handBackLine = ({ title, run, outcome }: Record<string, any>) =>
  `${run ? 'Provider run' : 'Session'} "${title}" ${outcome === 'ok' ? 'answered' : outcome === 'failed' ? 'failed' : 'needs you'}`;

/**
 * Opens a conversation, or resumes a session, and runs it in plain lines: one line in, the answer out as it streams. `/quit` leaves and the
 * session stays open until the host closes it for being idle. Ctrl+C (`sigint`) while a turn runs interrupts it and returns to the prompt; at the prompt it leaves.
 */
async function converse(client: CarrierClient<Hello>, { start, input, pollMs, keepMs, sigint }: { start: { cmd: 'open'; agent?: string; folder: string } | { cmd: 'resume'; sessionId: string }; input: Readable; pollMs: number; keepMs: number; sigint: EventEmitter }) {
  const write = (text: string) => void process.stdout.write(text);
  let opened;
  try {
    opened = (await client.request(start.cmd, start.cmd === 'open' ? { ...(start.agent !== undefined && { agent: start.agent }), folder: start.folder } : { sessionId: start.sessionId })) as { session: { id: string; agent: string; folder: string } };
  } catch (error) {
    throw new CliError(1, error instanceof Error ? error.message : String(error));
  }
  const sessionId = opened.session.id;
  write(`Chat ${sessionId} with ${opened.session.agent} in ${opened.session.folder}. /options, /option <id> <value>, /agent <name>, /quit leaves it open for a while.\n`);

  let cursor = 0;
  let printed = 0; // characters of the message being written that are already on screen
  let held = { id: 0, text: '' }; // the message being written as the host's replies built it: they bring only what is new
  let finished = false; // a turn_end has been shown
  const show = (reply: Reply) => {
    for (const event of reply.events) {
      if (event.kind === 'assistant') write(`${String(event.text).slice(printed)}\n`), (printed = 0);
      else if (event.kind === 'tool_start') write(`  [${event.tool}${event.arg ? ` ${event.arg}` : ''}]\n`);
      else if (event.kind === 'error') write(`error: ${event.text}\n`);
      else if (event.kind === 'notice' || event.kind === 'wake') write(`[${event.text}]\n`);
      else if (event.kind === 'handback') write(`[${handBackLine(event)}]\n`);
      else if (event.kind === 'page') write(`[page: ${event.title}]\n`);
      else if (event.kind === 'turn_end') {
        finished = true;
        printed = 0;
        if (event.outcome === 'interrupted') write('\n[interrupted]\n');
      }
    }
    const { id, from, text } = reply.streaming;
    held = { id, text: from === 0 ? text : held.text + text };
    if (held.text.length > printed) write(held.text.slice(printed)), (printed = held.text.length);
    cursor = reply.cursor;
  };
  const poll = async () => (await client.request('events', { sessionId, after: cursor, limit: 200, streamed: { id: held.id, length: held.text.length } })) as Reply;

  let waitingOn = false; // a resumed session that was waiting for an approval when the person left
  if (start.cmd === 'resume') {
    const page = (await client.request('events', { sessionId, before: 'end', limit: HISTORY_EVENTS })) as Reply;
    const tail = page.events;
    cursor = page.cursor;
    waitingOn = page.approvals.length > 0;
    for (const event of tail) {
      if (event.kind === 'user') write(`> ${event.text}\n`);
      else if (event.kind === 'assistant') write(`${event.text}\n`);
      else if (event.kind === 'tool_start') write(`  [${event.tool}${event.arg ? ` ${event.arg}` : ''}]\n`);
      else if (event.kind === 'error') write(`error: ${event.text}\n`);
      else if (event.kind === 'notice' || event.kind === 'wake') write(`[${event.text}]\n`);
      else if (event.kind === 'handback') write(`[${handBackLine(event)}]\n`);
      else if (event.kind === 'page') write(`[page: ${event.title}]\n`);
    }
  }

  const reader = createInterface({ input });
  const lines = reader[Symbol.asyncIterator]();
  // A line asked for and not used (the approval it was for was answered elsewhere) stays asked for, so the next read gets it.
  let waiting: Promise<IteratorResult<string>> | undefined;
  const nextLine = () => (waiting ??= lines.next());
  const used = () => void (waiting = undefined);
  let turning = false;
  let left = false;
  const onSigint = () => {
    if (turning === false) return reader.close(); // at the prompt: leave, as /quit does
    client.request('interrupt', { sessionId }).catch((error) => write(`${error instanceof Error ? error.message : String(error)}\n`));
  };
  sigint.on('SIGINT', onSigint);

  /** Shows an approval with the provider's choices and sends the one the person picks; gives up when it is no longer pending (an interrupt, another client). */
  const decide = async (approval: Approval) => {
    if (approval.questions) {
      // ponytail: the terminal has no form for questions, it skips them; add one when the terminal needs it
      write(`${approval.tool} asks questions that need the app; skipping them\n`);
      return void (await client.request('answer', { sessionId, approvalId: approval.approvalId, choiceId: 'deny' }).catch((error) => write(`${error instanceof Error ? error.message : String(error)}\n`)));
    }
    write(`${approval.tool}${approval.arg ? ` ${approval.arg}` : ''} needs your approval:\n${approval.choices.map((choice, i) => `  ${i + 1}) ${choice.label}\n`).join('')}`);
    const watch = { on: true, still: () => watch.on };
    const gone = (async () => {
      while (watch.on) {
        await sleep(pollMs);
        const reply = await poll();
        if (watch.still() === false) return;
        show(reply);
        if (reply.approvals.some((a) => a.approvalId === approval.approvalId) === false) return;
      }
    })();
    try {
      for (;;) {
        write('choose> ');
        const got = await Promise.race([nextLine(), gone]);
        if (got === undefined) return write('\n');
        used();
        if (got.done) return void (left = true); // the person left: the approval stays pending
        const text = String(got.value).trim();
        const choice = approval.choices[Number(text) - 1] ?? approval.choices.find((c) => c.id === text);
        if (choice === undefined) {
          write(`Type a number from 1 to ${approval.choices.length}\n`);
          continue;
        }
        watch.on = false;
        try {
          await client.request('answer', { sessionId, approvalId: approval.approvalId, choiceId: choice.id });
        } catch (error) {
          write(`${error instanceof Error ? error.message : String(error)}\n`);
        }
        return;
      }
    } finally {
      watch.on = false;
    }
  };
  const asked = new Set<string>();
  /** Follows the turn that runs until it ends, asking each approval it raises. */
  const follow = async () => {
    finished = false;
    while (finished === false && left === false) {
      const reply = await poll();
      show(reply);
      for (const approval of reply.approvals) {
        if (finished || left) break;
        if (asked.has(approval.approvalId)) continue;
        asked.add(approval.approvalId);
        await decide(approval);
      }
      if (finished === false && left === false) await sleep(pollMs);
    }
  };

  // A session that no request names closes after a while, and at the prompt nothing else asks: it is asked after the cursor, as /options does, so nothing waiting to be shown is consumed.
  // A failed ask is not said: the next real request tells the person the host is gone or the session closed.
  const keep = setInterval(() => void client.request('events', { sessionId, after: cursor, limit: 1 }).catch(() => {}), keepMs);
  try {
    if (waitingOn) {
      turning = true;
      try {
        await follow();
      } catch (error) {
        write(`${error instanceof Error ? error.message : String(error)}\n`);
      } finally {
        turning = false;
      }
    }
    while (left === false) {
      write('> ');
      const { value, done } = await nextLine();
      used();
      const text = done ? '/quit' : String(value).trim();
      if (text === '/quit') break;
      if (text === '') continue;
      if (text === '/options' || text.startsWith('/option ')) {
        try {
          if (text === '/options') {
            // after the cursor, so what is waiting to be shown is not consumed
            const { options } = (await client.request('events', { sessionId, after: cursor, limit: 1 })) as Reply;
            write(options.map(describeOption).join('') || 'This agent lists no options.\n');
          } else {
            const [id, value, ...extra] = text.split(/\s+/).slice(1);
            if (id === undefined || value === undefined || extra.length > 0) {
              write('Usage: /option <id> <value>\n');
              continue;
            }
            const { options } = (await client.request('setOption', { sessionId, option: id, value })) as Pick<Reply, 'options'>;
            write(describeOption(options.find((o) => o.id === id)!));
          }
        } catch (error) {
          write(`${error instanceof Error ? error.message : String(error)}\n`);
        }
        continue;
      }
      if (text === '/agent' || text.startsWith('/agent ')) {
        const [name, ...extra] = text.split(/\s+/).slice(1);
        if (name === undefined || extra.length > 0) {
          write('Usage: /agent <name>\n');
          continue;
        }
        try {
          const { session } = (await client.request('switchAgent', { sessionId, agent: name })) as { session: { agent: string } };
          write(`The agent is now ${session.agent}.\n`);
        } catch (error) {
          write(`${error instanceof Error ? error.message : String(error)}\n`);
        }
        continue;
      }
      turning = true;
      try {
        await client.request('send', { sessionId, text });
        await follow();
      } catch (error) {
        write(`${error instanceof Error ? error.message : String(error)}\n`);
      } finally {
        turning = false;
      }
    }
  } finally {
    clearInterval(keep);
    sigint.off('SIGINT', onSigint);
  }
  write('\n');
}

/**
 * `carrier chat --workspace <folder> [--agent <name>]`, `--resume <id>`, `--list [--archived]`, `--archive|--unarchive|--delete <id>` and `--stop`. A host is started on demand by --list and
 * by a chat (`start` is replaceable in tests). The host is the one in the Carrier folder (`CARRIER_HOME`, else `~/.carrier`). Returns the exit code.
 */
export async function chatCommand(
  flags: { list?: boolean; archived?: boolean; stop?: boolean; workspace?: string; agent?: string; resume?: string; archive?: string; unarchive?: string; delete?: string },
  { start = startDetached, input = process.stdin, pollMs = POLL_MS, keepMs = KEEP_MS, now = Date.now, sigint = process }: { start?: typeof startDetached; input?: Readable; pollMs?: number; keepMs?: number; now?: () => number; sigint?: EventEmitter } = {},
): Promise<number> {
  const socketPath = sessionsPlacesOf().socket;
  if (flags.stop) {
    // a service left running from before an upgrade is stopped whatever protocol it speaks
    const client = await connectHost(socketPath, undefined, true);
    if (client === null) {
      process.stdout.write('No sessions service is running\n');
      return 0;
    }
    await client.request('stop');
    client.close();
    if ((await socketGone(socketPath)) === false) throw new CliError(1, `The sessions service still answers on ${socketPath} after 15 seconds`);
    process.stdout.write('Sessions service stopped\n');
    return 0;
  }
  if (flags.list) {
    const client = await hostClient(socketPath, start);
    const { sessions } = (await client.request('list', flags.archived ? { archived: true } : {})) as { sessions: { id: string; agent: string; folder: string; state: string; live: boolean; lastActiveAt: number }[] };
    client.close();
    if (sessions.length === 0) process.stdout.write(flags.archived ? 'No archived chat sessions.\n' : 'No chat sessions.\n');
    // a session whose agent is not running is closed, whatever state it was left in
    for (const s of sessions) process.stdout.write(`${s.id}  ${s.agent}  ${s.live ? s.state : 'closed'}  ${ageOf(now() - s.lastActiveAt)}  ${s.folder}\n`);
    return 0;
  }
  const change =
    flags.archive !== undefined ? ([flags.archive, 'archive', { archived: true }, 'archived'] as const)
    : flags.unarchive !== undefined ? ([flags.unarchive, 'archive', { archived: false }, 'unarchived'] as const)
    : flags.delete !== undefined ? ([flags.delete, 'delete', {}, 'deleted'] as const)
    : undefined;
  if (change !== undefined) {
    const [sessionId, cmd, extra, done] = change;
    const client = await hostClient(socketPath, start);
    try {
      await client.request(cmd, { sessionId, ...extra });
    } catch (error) {
      throw new CliError(1, error instanceof Error ? error.message : String(error));
    } finally {
      client.close();
    }
    process.stdout.write(`Session ${sessionId} ${done}\n`);
    return 0;
  }
  if (flags.resume !== undefined) {
    const client = await hostClient(socketPath, start);
    try {
      await converse(client, { start: { cmd: 'resume', sessionId: flags.resume }, input, pollMs, keepMs, sigint });
    } finally {
      client.close();
    }
    return 0;
  }
  if (flags.workspace !== undefined) {
    const client = await hostClient(socketPath, start);
    try {
      // with no --agent the host starts it with its own (the `newSession` of its sessions.json, else its first agent)
      await converse(client, { start: { cmd: 'open', agent: flags.agent, folder: resolve(flags.workspace) }, input, pollMs, keepMs, sigint });
    } finally {
      client.close();
    }
    return 0;
  }
  throw new CliError(2, 'Usage: carrier chat --workspace <folder> [--agent <name>] | --resume <id> | --list [--archived] | --archive|--unarchive|--delete <id> | --stop');
}
