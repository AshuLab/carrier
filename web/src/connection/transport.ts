/** Why a connection ended. `denied` needs a new access to this page and `unknownHost` is a host that was removed; `needsToken` and `blocked` are for the person to put right, here or on that host; the others may pass. */
export type Ended = 'denied' | 'unknownHost' | 'needsToken' | 'blocked' | 'unreachable' | 'noService' | 'lost';

/** What carries the messages of one connection to a service, one JSON text each, and knows nothing of what they say. Electron will be another one of these. */
export type Transport = { /** Before the connection opens, it waits for it. */ send(message: string): void; close(): void };
export type OpenTransport = (service: 'sessions' | 'engine' | 'audio', on: { message(text: string): void; ended(why: Ended): void }) => Transport;
