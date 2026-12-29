import type { TextParams } from '../../orchestration/text-params.ts';

/** A file of a model: where it comes from, and what it must be. */
export type ModelFile = { path: string; url: string; bytes: number; sha256: string };
export type Voice = {
  id: string;
  name: string;
  female: boolean;
  /** What it is like, one of `callsVoiceTrait` in the copy. */
  trait: 'mellow' | 'playful' | 'announcer' | 'confident' | 'gentle' | 'dynamic' | 'deep' | 'polished' | 'youthful';
};

type Common = {
  id: string;
  name: string;
  /** The engine that runs it (`engines/`). */
  engine: string;
  /** Who made it. */
  maker: string;
  licence: string;
  /** Its page, with its licence. */
  card: string;
  files: ModelFile[];
  /** Base codes ("es"). */
  languages: string[];
};
/** Turns speech into text. `partial` is how its text comes while the person talks: again and again over what is open, or once at the end. */
export type HearingModel = Common & { does: 'hears'; detectsLanguage: boolean; partial: 'chunked' | 'atTheEnd'; /** Fast enough to answer in a call. */ inCalls: boolean };
/** Turns text into speech. The first voice is the default. */
export type SpeakingModel = Common & { does: 'speaks'; voices: Voice[] };
export type Model = HearingModel | SpeakingModel;

export type ModelState =
  | { is: 'absent' }
  /** From 0 to 1, by hundredths. */
  | { is: 'downloading'; part: number }
  | { is: 'failed'; error: string; code: string; params: TextParams }
  | { is: 'ready' };

type Told<Of extends Model> = Omit<Of, 'files' | 'engine'>;
/** A model as a client is told of it. */
export type ModelStatus = (Told<HearingModel> | Told<SpeakingModel>) & {
  bytes: number;
  state: ModelState;
  /** Something uses it now, so it cannot be deleted. */
  inUse: boolean;
};
