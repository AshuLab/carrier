import type { VoiceNow } from '../audio/bands.ts';
import type { AudioChoice } from '../audio/choices.ts';
import type { CallLanguage } from './language.ts';

// What a call needs of the machine: ears and a voice. It says nothing of sessions, so the engine can be any.

/** What the ears tell. A stretch of speech goes from `began` to `said`, or to `nothing` when it was a noise. */
export type Heard = {
  began(): void;
  /** What is understood until now of who is still talking. */
  talking(words: string): void;
  nothing(): void;
  said(words: string): void;
  /** They hear no more. */
  failed(cause: Error): void;
};
/** The microphone and the speaker of one call, with the echo taken out. */
export type CallAudio = {
  mute(on: boolean): void;
  /** Says a sentence after the ones before it: `began` when it has sound to give; resolves, once it is made, with when it will have sounded. */
  say(text: string, began: () => void): Promise<number>;
  /** Drops what sounds and what is being made. */
  hush(): void;
  /** Lowers the voice while it is not known whether the person takes the word. */
  duck(on: boolean): void;
  /** Since when the voice sounds; undefined while it does not. */
  soundingSince(): number | undefined;
  /** What sounds now, the agent's voice or the person's. */
  voice(): VoiceNow;
  close(): void;
};
/** A model a call still has to download. */
export type MissingModel = { name: string; does: 'hears' | 'speaks'; bytes: number };
export type CallEngine = {
  /** The models it still has to download; none when they are on the disk. */
  missing(language: CallLanguage): Promise<MissingModel[]>;
  /** Downloads and loads them; `downloading` hears how much is on the disk, from 0 to 1. */
  ready(language: CallLanguage, downloading?: (part: number) => void): Promise<void>;
  /** Asks for the microphone and begins to hear. */
  open(how: { language: CallLanguage; voice: string; input?: AudioChoice; output?: AudioChoice }, heard: Heard): Promise<CallAudio>;
};
