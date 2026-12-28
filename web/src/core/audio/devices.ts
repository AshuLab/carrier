import type { AudioChoice } from './choices.ts';

// The microphone and the speaker, which `platform/` gives. Sound is mono samples from -1 to 1.

export type AudioSide = 'input' | 'output';
export type AudioUse = 'dictation' | 'call';
/** The devices there are. */
export type DevicesNow = Record<AudioSide, AudioChoice[]> & { /** The name of the system's own one, when it is told. */ system: Partial<Record<AudioSide, string>> };
export type Hardware = { read(): Promise<DevicesNow>; /** Tells when one is plugged in or taken out. */ watch(changed: () => void): void };

/** What the core hears, in samples per second. */
export const HEARD_RATE = 16_000;

/** Asks for the microphone and gives what it hears at `HEARD_RATE`, in pieces of some 100 ms. The person's device, or the system's when it is gone. */
export type Microphone = (device: AudioChoice | undefined, on: { sound(samples: Float32Array): void; /** It hears no more. */ lost(): void }) => Promise<{ /** What it hears now. */ bands(): number[]; close(): void }>;

export type Speaker = (device: AudioChoice | undefined) => Promise<{
  /** After what is already waiting. */
  play(samples: Float32Array, rate: number): void;
  /** When what was given will have sounded. */
  endsAt(): number;
  /** Since when it sounds without a break; undefined while it does not. */
  soundingSince(): number | undefined;
  /** What sounds now. */
  bands(): number[];
  hush(): void;
  duck(on: boolean): void;
  close(): void;
}>;
