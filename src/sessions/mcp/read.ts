import { z } from 'zod';
import { defineTool, type StoredEvent } from '../mcp.ts';
import { ChatRefused } from '../runner.ts';

const LIST_TEXT = 1500;
const PART = 4000;
// What each view lists. Reasoning is in neither, and a tool call is its start (its end only says how it went).
const kinds = { messages: ['user', 'assistant', 'wake'], activity: ['user', 'assistant', 'wake', 'tool_start'] };

const when = z.iso.datetime({ offset: true, error: 'must be an ISO 8601 date-time such as 2026-12-14T09:30:00Z' }).optional();

const noSession = () => new ChatRefused('session.read.noSession', 'There is no such session');
const noItem = () => new ChatRefused('session.read.noItem', 'There is no such item');

/** What an event says in the history: a message as it was said (a command the person invoked is stored as the command), a tool call as one line with no output. */
const textOf = (event: StoredEvent, status: Record<string, 'ok' | 'err'>) =>
  event.kind === 'tool_start' ? `${String(event.data.tool)}${typeof event.data.arg === 'string' && event.data.arg !== '' ? ` ${event.data.arg}` : ''} (${status[String(event.data.callId)] ?? 'running'})`
  : event.kind === 'wake' ? [event.data.text, event.data.answer].filter((part) => typeof part === 'string' && part !== '').join('\n\n')
  : String(event.data.text ?? '');

/** A message another session sent is stored as the person's with who sent it (`from`): it reads as an agent's, with the sender, and never as something the person said. */
const sender = (event: StoredEvent) =>
  event.kind === 'user' && event.data.from !== undefined ? { kind: 'agent' as const, from: event.data.from } : event.kind === 'wake' ? { from: { sessionId: event.data.session, title: event.data.title } } : {};

/** The stored events of the calling session, so an agent that took over from another can read what came before; also those of its children or its parent, and of a session it reaches (ADR 0089), and nothing else. */
export const sessionRead = defineTool({
  name: 'session_read',
  description:
    "Reads the stored events of this session, or of another when sessionId names it (one of its children, its parent, or a session the person named with @ or this one created), oldest first. view 'messages' (default) lists what the person and the assistant said (a message another session sent has kind 'agent' and `from`, the sender's session id and title, since the person did not say it; kind 'wake' is a session you created ending its first task, with its answer, also with `from`); 'activity' also lists each tool call as one line, with no output. Reasoning is never returned. " +
    `A list holds at most limit events (1 to 100, default 40) after afterPosition (-1, the default, starts at the beginning); each event has a position, its id, and its text cut to ${LIST_TEXT} characters. ` +
    `Call again with afterPosition set to nextPosition until it is null. ` +
    `To find a place in a long session without reading it all: since and until (ISO 8601 date-times, since inclusive, until exclusive) keep the events stored in that interval, and since alone starts reading at that time, forward as above. ` +
    `fromEnd true answers the newest events, and beforePosition the events just before that position: both still come oldest first, and the reply has earlierPosition instead of nextPosition, the position to pass as beforePosition for the earlier ones, null when there are none. Pass only one of afterPosition, beforePosition and fromEnd. `+
    `To read one event whole, pass its id as itemId: it answers ${PART} characters at a time with nextTextOffset, which you pass back as textOffset until it is null.`,
  access: 'readsAsSession',
  // no defaults in the schema: a client would read a defaulted key as required
  input: z
    .strictObject({
      sessionId: z.string().max(100).optional(),
      view: z.enum(['messages', 'activity']).optional(),
      afterPosition: z.int().min(-1).optional(),
      beforePosition: z.int().min(0).optional(),
      fromEnd: z.boolean().optional(),
      since: when,
      until: when,
      limit: z.int().min(1).max(100).optional(),
      itemId: z.string().max(100).optional(),
      textOffset: z.int().min(0).optional(),
    })
    .refine((args) => args.textOffset === undefined || args.itemId !== undefined, { message: 'textOffset needs an itemId' })
    .refine((args) => [args.afterPosition !== undefined, args.beforePosition !== undefined, args.fromEnd === true].filter(Boolean).length <= 1, { message: 'afterPosition reads forward, beforePosition and fromEnd read backward: pass only one of them' }),
  handler: ({ sessionId: asked, view = 'messages', afterPosition = -1, beforePosition, fromEnd, since, until, limit = 40, itemId, textOffset = 0 }, ctx) => {
    const { sessions } = ctx;
    if (asked !== undefined && asked !== ctx.sessionId && !sessions.related(ctx.sessionId, asked)) throw noSession(); // the same words as a session that does not exist
    const sessionId = asked ?? ctx.sessionId;

    if (itemId !== undefined) {
      const position = /^(0|[1-9]\d*)$/.test(itemId) ? Number(itemId) : NaN;
      const event = Number.isSafeInteger(position) ? sessions.storedEvent(sessionId, position, kinds.activity) : undefined;
      if (event === undefined) throw noItem();
      const text = textOf(event, sessions.toolStatuses(sessionId, event.kind === 'tool_start' ? [String(event.data.callId)] : []));
      const next = textOffset + PART;
      return { itemId, ...sender(event), text: text.slice(textOffset, next), nextTextOffset: next < text.length ? next : null };
    }

    // one more than asked, to know whether the end was reached
    const before = beforePosition ?? (fromEnd === true ? ('end' as const) : undefined);
    const found = sessions.storedEvents(sessionId, { after: afterPosition, ...(before !== undefined && { before }), ...(since !== undefined && { since: Date.parse(since) }), ...(until !== undefined && { until: Date.parse(until) }), kinds: kinds[view], limit: limit + 1 });
    // read backward the extra one is the oldest, and what is kept is the newest `limit`
    const page = before === undefined ? found.slice(0, limit) : found.slice(Math.max(found.length - limit, 0));
    const status = sessions.toolStatuses(sessionId, page.filter((event) => event.kind === 'tool_start').map((event) => String(event.data.callId)));
    const reply = {
      events: page.map((event) => ({ position: event.position, id: String(event.position), kind: event.kind === 'tool_start' ? 'tool' : event.kind, ...sender(event), text: textOf(event, status).slice(0, LIST_TEXT) })),
    };
    if (before === undefined) return { ...reply, nextPosition: found.length > limit ? page.at(-1)!.position : null };
    return { ...reply, earlierPosition: found.length > limit ? page[0]!.position : null };
  },
});
