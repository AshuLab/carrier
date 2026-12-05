import type { TextParams } from '../orchestration/text-params.ts';

// What a service says to a front-end, whatever the connection that carries it ([0068](../../docs/adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
// Nothing in here knows a service's requests or how a message travels; the engine and the sessions service each add their own requests on top.

/** The first message of a connection: who answers, which version, and the optional requests it takes (a front-end checks them before asking, so an older service still works). */
export type Hello = { event: 'hello'; protocol: 1; pid: number; startedAt: number; version: string; capabilities: string[] };

export type Reply = { id: number; ok: true; data?: unknown } | { id: number | null; ok: false; error: string; code?: string; params?: TextParams };

/** A refused reply: the words in `error` as always, the code and its parameters beside them ([ADR 0055](../../docs/adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)). Also what the sessions socket answers for its fixed errors. */
export const refused = (id: number | null, code: string, error: string, params: TextParams = {}): Reply => ({ id, ok: false, error, code, params });
