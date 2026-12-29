import { z } from 'zod';
import type { Voice } from '../audio/models/model.ts';
import { longestSound } from '../audio/requests.ts';

// What a phone asks of the call service: it is the microphone and the speaker of a call, and the call is here. Sound travels as in the audio core (`src/audio/requests.ts`).

const id = z.number().int().min(0);
/** The phone's language. */
const locale = z.string().regex(/^[A-Za-z]{2,3}([-_][A-Za-z0-9]+)*$/).max(35);
const choice = z.string().max(200);

export const callRequest = z.discriminatedUnion('cmd', [
  /** Calls. `locale` is the phone's: the words come in it, and the call speaks it when the voice can. */
  z.strictObject({ id, cmd: z.literal('start'), locale }),
  /** What the microphone hears, at 16,000 Hz and with no echo. */
  z.strictObject({ id, cmd: z.literal('hear'), sound: z.base64().max(longestSound) }),
  z.strictObject({ id, cmd: z.literal('mute'), on: z.boolean() }),
  /** Written instead of said. */
  z.strictObject({ id, cmd: z.literal('write'), text: z.string().trim().min(1).max(20_000) }),
  /** Allows what the agent waits for, or not. */
  z.strictObject({ id, cmd: z.literal('answer'), allow: z.boolean() }),
  z.strictObject({ id, cmd: z.literal('hangUp') }),
  /** What is chosen for the calls of phones with this host, and what there is to choose. */
  z.strictObject({ id, cmd: z.literal('settings'), locale }),
  /** Changes what it names and answers as `settings`. Empty is automatic. A call that is on keeps what it began with. */
  z.strictObject({ id, cmd: z.literal('change'), locale, agent: choice.optional(), model: choice.optional(), language: choice.optional(), voice: choice.optional(), messageBox: z.boolean().optional() }),
  /** A phrase in a voice, to choose one. */
  z.strictObject({ id, cmd: z.literal('sample'), locale, voice: choice }),
]);
export type CallRequest = z.infer<typeof callRequest>;

export type CallSettings = {
  /** Who can take a call, by name. */
  agents: string[];
  agent?: string;
  /** The ones of `agent`. */
  models: { id: string; label: string }[];
  /** Empty is automatic, as in `language`. */
  model: string;
  languages: string[];
  language: string;
  /** What a call speaks now. */
  spoken: string;
  voices: Voice[];
  voice?: string;
  /** The voice model is on the disk: hearing a voice downloads nothing. */
  canSample: boolean;
  /** The message box shows as a call opens. */
  messageBox: boolean;
};
/** Base64 of 16-bit little-endian mono PCM at `rate`. */
export type CallSample = { sound: string; rate: number };

/** What the service says by itself. */
export type CallNotice =
  | { event: 'state'; phase: string; words: string; muted: boolean; answeredAt?: number; caption?: string; asks?: string; messageBox: boolean }
  /** To play after what waits: base64 of 16-bit little-endian mono PCM at `rate`. */
  | { event: 'sound'; sound: string; rate: number }
  /** Drops what sounds and what waits. */
  | { event: 'hush' }
  /** Lowers the voice while it is not known whether the person takes the word. */
  | { event: 'duck'; on: boolean };
