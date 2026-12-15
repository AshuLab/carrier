// Measures the sessions service's `list` with many sessions, alone and next to a busy `events` read (the epic "Sessions that open fast", docs/research/sessions-opening-and-use.md).
// It writes a `sessions.db` into a scratch Carrier folder, starts the real service on it (its own process) and asks it over its socket.
//
//   CARRIER_HOME=$(mktemp -d /tmp/carrier.XXXXXX) node scripts/measure-sessions-list.ts [sessions=200] [events=5005]
//
// Never run it against ~/.carrier: it refuses any folder that is not under /tmp/carrier.
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, realpathSync } from 'node:fs';
import { loadavg } from 'node:os';
import { join } from 'node:path';
import { sessionsPlacesOf } from '../src/config/places.ts';
import { openSessionsDatabase } from '../src/sessions/db.ts';
import { chatEvents, chatTurns, sessions } from '../src/sessions/schema.ts';
import { connectControl, type CarrierClient } from '../src/terminal/cli/control-client.ts';

// the real path of both, so a `..` or a link out of /tmp does not pass (on macOS /tmp is itself a link to /private/tmp)
const scratch = join(realpathSync('/tmp'), 'carrier.');
const home = existsSync(process.env.CARRIER_HOME ?? '') ? realpathSync(process.env.CARRIER_HOME!) : '';
if (home.startsWith(scratch) === false) throw new Error('CARRIER_HOME must be an existing scratch folder under /tmp/carrier.*');
process.env.CARRIER_HOME = home;
const sessionCount = Number(process.argv[2] ?? 200);
const bigEvents = Number(process.argv[3] ?? 5005);
const smallEvents = 21; // three turns of seven events, as a short session

const places = sessionsPlacesOf();
mkdirSync(places.state, { recursive: true, mode: 0o700 });
const work = join(home, 'work');
mkdirSync(work, { recursive: true });

// the rows: one long session and the rest short ones, every one with its turns (what `list` reads of each)
const now = Date.now();
const ids = Array.from({ length: sessionCount }, (_, i) => `00000000-0000-4000-8000-${String(i + 1).padStart(12, '0')}`);
const db = openSessionsDatabase(join(places.state, 'sessions.db'));
db.insert(sessions)
  .values(ids.map((id, i) => ({ id, agent: 'claude', harness: 'claude' as const, folder: work, title: `Session ${i + 1}`, titleSource: 'first_line' as const, createdAt: now - i * 60_000, lastActiveAt: now - i * 60_000 })))
  .run();
const events: (typeof chatEvents.$inferInsert)[] = [];
const turns: (typeof chatTurns.$inferInsert)[] = [];
ids.forEach((sessionId, index) => {
  const total = index === 0 ? bigEvents : smallEvents;
  let at = now - 3_600_000;
  const add = (kind: string, data: Record<string, unknown> = {}) => events.push({ sessionId, at: (at += 700), kind, data });
  for (let round = 0; events.filter((e) => e.sessionId === sessionId).length < total; round++) {
    add('user', { text: `Round ${round + 1}: look at module ${round} and tell me what to change.` });
    add('tool_start', { callId: `r${round}a`, tool: 'Read', arg: `src/module${round}.ts` });
    add('tool_end', { callId: `r${round}a`, tool: 'Read', output: ['export const ttl = 60'], status: 'ok' });
    add('tool_start', { callId: `r${round}b`, tool: 'Bash', arg: `pnpm test module${round}` });
    add('tool_end', { callId: `r${round}b`, tool: 'Bash', output: ['Tests 2 failed'], status: 'err' });
    add('assistant', { text: `Module ${round} has two problems:\n\n- the algorithm is \`HS256\`\n- the ttl is not read from the config` });
    add('turn_end', { outcome: 'ok' });
    turns.push({ sessionId, startedAt: at, harness: 'claude', agent: 'claude', model: 'claude-sonnet-5-5', outcome: 'ok', durationMs: 4000, toolCalls: 2 });
  }
});
// the loop above stops on a round boundary: the long session has `bigEvents` rounded up to a multiple of seven
for (let from = 0; from < events.length; from += 500) db.insert(chatEvents).values(events.slice(from, from + 500)).run();
for (let from = 0; from < turns.length; from += 500) db.insert(chatTurns).values(turns.slice(from, from + 500)).run();
const stored = events.filter((e) => e.sessionId === ids[0]).length;
db.$client.close();

const host = spawn(process.execPath, [join(import.meta.dirname, '../src/terminal/cli/main.ts'), 'sessions-host'], { env: { ...process.env, CARRIER_HOME: home }, stdio: 'ignore' });
const socket = places.socket;
const stop = () => host.kill('SIGTERM'); // only the process this script started
process.on('exit', stop);
for (let waited = 0; existsSync(socket) === false; waited += 50) {
  if (waited > 20_000) throw new Error('the sessions service did not start');
  await new Promise((resolve) => setTimeout(resolve, 50));
}

const ms = (n: number) => `${n.toFixed(1)} ms`;
const summary = (label: string, times: number[]) => {
  const sorted = [...times].sort((a, b) => a - b);
  const at = (p: number) => sorted[Math.min(sorted.length - 1, Math.floor(p * sorted.length))]!;
  console.log(`${label.padEnd(58)} n=${String(times.length).padStart(4)}  p50 ${ms(at(0.5)).padStart(9)}  p95 ${ms(at(0.95)).padStart(9)}  max ${ms(sorted.at(-1)!).padStart(9)}`);
};
const timed = async (client: CarrierClient<never>, cmd: string, fields?: Record<string, unknown>) => {
  const started = performance.now();
  await client.request(cmd, fields);
  return performance.now() - started;
};
const a = (await connectControl(socket, { timeoutMs: 30_000 })) as unknown as CarrierClient<never>;
const b = (await connectControl(socket, { timeoutMs: 30_000 })) as unknown as CarrierClient<never>;
const page = (after: number) => ({ sessionId: ids[0], after, limit: 200 });

// opening the long session: its pages from the first event, one after the other, as the app reads them
const openOnce = async (into: number[]) => {
  for (let after = 0; ; ) {
    const started = performance.now();
    const reply = (await a.request('events', page(after))) as { events: unknown[]; cursor: number };
    into.push(performance.now() - started);
    if (reply.events.length < 200) return;
    after = reply.cursor;
  }
};
const warm: number[] = [];
await openOnce(warm);

console.log(`${sessionCount} sessions, the first with ${stored} events and the others with ${smallEvents}; the service is its own process (${process.platform}, node ${process.version}, load average ${loadavg()[0]!.toFixed(1)})`);
const eventsAlone: number[] = [];
for (let i = 0; i < 10; i++) await openOnce(eventsAlone);
summary('events, a page of 200, alone', eventsAlone);
const listAlone: number[] = [];
for (let i = 0; i < 100; i++) listAlone.push(await timed(a, 'list', { archived: false }));
summary(`list, ${sessionCount} sessions, alone`, listAlone);

// a client that opens the long session over and over while the other asks `list`
const duringOpening = async (askEvery: number | undefined, seconds: number) => {
  const pages: number[] = [];
  const lists: number[] = [];
  const until = performance.now() + seconds * 1000;
  const asking = (async () => {
    while (performance.now() < until) {
      lists.push(await timed(b, 'list', { archived: false }));
      if (askEvery !== undefined) await new Promise((resolve) => setTimeout(resolve, askEvery));
    }
  })();
  while (performance.now() < until) await openOnce(pages);
  await asking;
  return { pages, lists };
};
const everySecond = await duringOpening(1000, 10);
summary('events, a page of 200, with a list asked every second', everySecond.pages);
summary('list, with events pages read back to back', everySecond.lists);
const backToBack = await duringOpening(undefined, 10);
summary('events, a page of 200, with lists asked back to back', backToBack.pages);
summary('list, asked back to back with events pages', backToBack.lists);

a.close();
b.close();
stop();
