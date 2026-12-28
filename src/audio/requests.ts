import { z } from 'zod';

// What a client asks of the audio core. Sound travels as base64 of 16-bit little-endian mono PCM (`pcm.ts`), so a line stays a line of JSON.

const id = z.number().int().min(0);
/** The client's own name for a stream or an utterance; a connection has its own. */
const name = z.string().min(1).max(64);
const model = z.string().min(1).max(64);
/** A base code ("es"); null lets a model that can detect it do so. */
const language = z.string().regex(/^[a-z]{2,3}$/);

/** The longest piece of sound in one line: ten seconds of what is heard. */
export const longestSound = 440_000;
export const longestText = 2_000;

export const audioRequest = z.discriminatedUnion('cmd', [
  /** Every model there is, with where each stands. */
  z.strictObject({ id, cmd: z.literal('models') }),
  /** Answers when the download starts: the `models` notice says how it goes. */
  z.strictObject({ id, cmd: z.literal('download'), model }),
  z.strictObject({ id, cmd: z.literal('cancelDownload'), model }),
  z.strictObject({ id, cmd: z.literal('deleteModel'), model }),
  /** Loads a model that is on the disk, and answers when it can be used. It stays loaded while this client is connected, or until it prepares another of its kind. */
  z.strictObject({ id, cmd: z.literal('prepare'), model }),
  /** Begins to hear, and answers when its model is loaded; what is heard before that waits for it. A dictation is one text that grows; a call is turns, each ended by a silence. */
  z.strictObject({ id, cmd: z.literal('listen'), stream: name, model, language: language.nullable(), how: z.enum(['dictation', 'call']) }),
  /** More of what the microphone hears, at 16,000 Hz. */
  z.strictObject({ id, cmd: z.literal('hear'), stream: name, sound: z.base64().max(longestSound) }),
  /** Of a call: whether what the person says is written while they still talk, which is only of use over the voice. */
  z.strictObject({ id, cmd: z.literal('follow'), stream: name, on: z.boolean() }),
  /** Of a call: forgets a turn that was open. */
  z.strictObject({ id, cmd: z.literal('forget'), stream: name }),
  /** There is no more sound: the last text comes, and then `ended`. */
  z.strictObject({ id, cmd: z.literal('finish'), stream: name }),
  /** Ends it with no more text. */
  z.strictObject({ id, cmd: z.literal('leave'), stream: name }),
  /** Says a text: its sound comes in `sound` notices, and the answer when there is no more. */
  z.strictObject({ id, cmd: z.literal('speak'), utterance: name, model, voice: z.string().min(1).max(64), language, text: z.string().min(1).max(longestText) }),
  /** Stops making the sound of one; its `speak` is answered. */
  z.strictObject({ id, cmd: z.literal('hush'), utterance: name }),
  z.strictObject({ id, cmd: z.literal('stop') }),
]);
export type AudioRequest = z.infer<typeof audioRequest>;
