/** Why a connection ended: `denied` needs a new access, the others may pass. */
export type Ended = 'denied' | 'noService' | 'lost';

/** What carries the messages of one connection to a service, one JSON text each, and knows nothing of what they say. Electron will be another one of these. */
export type Transport = { send(message: string): void; close(): void };
export type OpenTransport = (service: 'sessions' | 'engine', on: { message(text: string): void; ended(why: Ended): void }) => Transport;
