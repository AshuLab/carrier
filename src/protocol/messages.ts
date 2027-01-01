import type { TextParams } from '../orchestration/text-params.ts';

// What a service says to a front-end, whatever the connection that carries it ([0068](../../docs/adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
// Nothing in here knows a service's requests or how a message travels; the engine and the sessions service each add their own requests on top.

/** The number every hello and the gateway's info announce and every front-end speaks; it rises with any change of a request or a reply, because Carrier keeps no compatibility between versions. */
export const protocolVersion = 3;

/** The first message of a connection: who answers and which version. A front-end that reads another protocol or version does not talk to it. */
export type Hello = { event: 'hello'; protocol: typeof protocolVersion; pid: number; startedAt: number; version: string };

/** The first line of a connection that comes through the remote one, from the gateway and not from the client: which device it is, its names null when nobody can tell. It gets no reply, and a connection without it is local. */
export type ConnectedDevice = { event: 'device'; name: string | null; os: string | null };

/** The engine's hello also lists the requests it answers, which its own CLI checks before it asks. The sessions service lists none: it answers all of its requests. */
export type EngineHello = Hello & { capabilities: string[] };

export type Reply = { id: number; ok: true; data?: unknown } | { id: number | null; ok: false; error: string; code?: string; params?: TextParams };

/** A refused reply: the words in `error` as always, the code and its parameters beside them ([ADR 0055](../../docs/adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)). Also what the sessions socket answers for its fixed errors. */
export const refused = (id: number | null, code: string, error: string, params: TextParams = {}): Reply => ({ id, ok: false, error, code, params });
