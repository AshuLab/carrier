import { SILENT, type VoiceLevels } from '../audio/levels.ts';
import { store } from '../../../../src/client/base/store.ts';
import { tentativeText, type Heard, type Range } from './tentative-text.ts';

/** What listens and turns it into text. It listens from the call on, and keeps the audio until its model is ready, so the first words are not lost. */
export type Listen = (on: {
  /** The seconds of audio so far; the first time says that it listens. */
  heard: (seconds: number) => void;
  /** What was heard, as it travels. */
  sound: (piece: string) => void;
  /** How loud it is now. */
  loud: (levels: VoiceLevels) => void;
  /** Its model is loaded. */
  ready: () => void;
  text: (heard: Heard) => void;
  /** There is no more text, after `stop`. */
  ended: () => void;
  failed: (cause: Error) => void;
}) => { stop: () => void; cancel: () => void; /** The one that hears, empty until it is known. */ model: () => string };

/** The box a dictation writes in. `tentative` is what may still change. */
export type DictationField = { owner: string; text: () => string; caret: () => number; put: (text: string, caret: number, tentative?: Range) => void };
export type Dictated = { owner: string; model: string; started: Date; text: string; cleaned?: string; audio: number; transcription: number; cleanupSeconds?: number; ending: 'stopped' | 'cancelled' | 'failed'; /** All that was heard, when it was asked for. */ sound?: string[] };

/** Why the dictation could not go on, besides what its parts say. */
export class DictationTimeout extends Error {
  readonly what: 'model' | 'answer';
  constructor(what: 'model' | 'answer') {
    super(what === 'model' ? 'The speech model did not get ready in time' : 'The speech model did not answer');
    this.what = what;
  }
}

export type DictationState = {
  /** `gettingReady` waits for the microphone, or for the model once the person stopped. */
  status: 'idle' | 'gettingReady' | 'listening' | 'transcribing' | 'cleaning';
  modelReady: boolean;
  /** The last text takes long enough to say so. */
  slow: boolean;
  owner?: string;
  failure?: { owner: string; cause: Error };
};
const idle = { status: 'idle', modelReady: false, slow: false, owner: undefined } satisfies DictationState;

/** How long a model has to get ready, and to answer after the stop with a second more for each of audio. */
export const ANSWER_MS = 30_000;
export const QUICK_MS = 250;

type Request = { field: DictationField; clean?: (text: string) => Promise<string>; keepsSound?: boolean };
type Run = Request & {
  writing: ReturnType<typeof tentativeText>;
  engine?: ReturnType<Listen>;
  finals: string[];
  partial: string;
  started: number;
  stopped?: number;
  answered?: number;
  audio: number;
  /** shortcut: held in memory until it ends, some 150 MB an hour; sent as it is heard if dictations get that long. */
  sound: string[];
  cleaned?: { text: string; seconds: number };
  timers: ReturnType<typeof setTimeout>[];
};

/** One dictation at a time, from the press to its text in the box. Whatever goes wrong, what was heard stays in it. */
export function dictationSession({ listen, onEnd }: { listen: Listen; onEnd: (dictated: Dictated) => void }) {
  const { state, set, subscribe } = store<DictationState>(idle);
  let run: Run | undefined;
  let queued: Request | undefined;
  let levels = SILENT;

  const after = (one: Run, ms: number, act: () => void) => void one.timers.push(setTimeout(act, ms));
  /** What is on screen stays, as done. */
  const settle = (one: Run) => {
    one.writing.close();
    if (one.partial !== '') one.finals.push(one.partial);
    one.partial = '';
    one.field.put(one.field.text(), one.field.caret());
  };
  const end = (one: Run, ending: Dictated['ending'], failure?: Error) => {
    if (run !== one) return;
    run = undefined;
    one.timers.forEach(clearTimeout);
    one.engine?.cancel();
    settle(one);
    const now = Date.now();
    set({ ...idle, failure: failure && { owner: one.field.owner, cause: failure } });
    onEnd({
      owner: one.field.owner,
      model: one.engine?.model() ?? '',
      started: new Date(one.started),
      text: one.finals.map((text) => text.trim()).filter(Boolean).join(' '),
      audio: one.audio,
      transcription: one.stopped === undefined ? 0 : ((one.answered ?? now) - one.stopped) / 1000,
      ending,
      ...(one.keepsSound && { sound: one.sound }),
      ...(one.cleaned && { cleaned: one.cleaned.text, cleanupSeconds: one.cleaned.seconds }),
    });
    const next = queued;
    queued = undefined;
    if (next) begin(next);
  };
  const waitForAnswer = (one: Run) => {
    set({ status: 'transcribing', slow: false });
    after(one, QUICK_MS, () => set({ slow: true }));
    after(one, ANSWER_MS + one.audio * 1000, () => end(one, 'failed', new DictationTimeout('answer')));
  };
  /** Puts the cleaned text in the place of what was dictated, if that is still as it was left. */
  const clean = async (one: Run) => {
    one.timers.forEach(clearTimeout);
    one.answered = Date.now();
    settle(one);
    const place = one.writing.written(one.field.text());
    const raw = place && one.field.text().slice(place.from, place.to);
    if (one.clean === undefined || raw === undefined || raw.trim() === '') return end(one, 'stopped');
    set({ status: 'cleaning', slow: false });
    const began = Date.now();
    let cleaned: string;
    try {
      cleaned = (await one.clean(raw.trim())).trim();
    } catch (error) {
      return end(one, 'stopped', error as Error);
    }
    if (run !== one) return;
    const text = one.field.text();
    const now = one.writing.written(text);
    if (now && text.slice(now.from, now.to) === raw) {
      const put = raw.replace(raw.trim(), () => cleaned); // the spaces around it are not the dictation's
      const caret = one.field.caret();
      one.field.put(text.slice(0, now.from) + put + text.slice(now.to), caret <= now.from ? caret : Math.max(caret, now.to) + put.length - raw.length);
      one.cleaned = { text: cleaned, seconds: (Date.now() - began) / 1000 };
    }
    end(one, 'stopped');
  };
  const begin = (request: Request) => {
    const { field } = request;
    const one: Run = { ...request, writing: tentativeText(field.caret(), field.text()), finals: [], partial: '', started: Date.now(), audio: 0, sound: [], timers: [] };
    run = one;
    levels = SILENT;
    set({ ...idle, status: 'gettingReady', owner: field.owner, failure: undefined });
    after(one, ANSWER_MS, () => state().modelReady || end(one, 'failed', new DictationTimeout('model')));
    /** What a dictation that ended still says is not for the next one. */
    const mine = <Args extends unknown[]>(act: (...args: Args) => void) => (...args: Args) => void (run === one && act(...args));
    one.engine = listen({
      heard: mine((seconds) => {
        one.audio = seconds;
        if (one.stopped === undefined && state().status === 'gettingReady') set({ status: 'listening' });
      }),
      sound: mine((piece) => void (one.keepsSound && one.sound.push(piece))),
      loud: mine((now) => void (levels = now)),
      ready: mine(() => {
        set({ modelReady: true });
        if (one.stopped !== undefined) waitForAnswer(one);
      }),
      text: mine((heard) => {
        const edit = one.writing.apply(heard, field.text(), field.caret());
        if (edit === undefined) return;
        if ('final' in heard) one.finals.push(heard.final);
        one.partial = 'final' in heard ? '' : heard.firm + heard.tentative;
        field.put(edit.text, edit.caret, one.writing.tentative());
      }),
      ended: mine(() => void clean(one)),
      failed: mine((cause) => end(one, 'failed', cause)),
    });
    if (run !== one) one.engine.cancel(); // it failed before it was here
  };
  /** Ends the listening and waits for the last text; a cleanup under way is left, with the text as it was heard. */
  const halt = () => {
    const one = run;
    if (one === undefined || (one.stopped !== undefined && state().status !== 'cleaning')) return;
    if (state().status === 'cleaning' || (one.audio === 0 && state().modelReady === false)) return end(one, 'stopped');
    one.stopped = Date.now();
    one.engine?.stop();
    if (state().modelReady) waitForAnswer(one);
    else set({ status: 'gettingReady' });
  };

  return {
    state,
    subscribe,
    /** How loud the voice is that it hears. */
    levels: () => levels,
    /** Begins at the caret of the box. Another that goes on is stopped first, and this one begins when it ends. */
    start: (request: Request) => {
      if (run === undefined) return begin(request);
      queued = request;
      halt();
    },
    /** Of one box when it is given: one that is typed in or left stops its own and no other's. */
    stop: (owner?: string) => {
      if (owner === undefined || queued?.field.owner === owner) queued = undefined;
      if (owner === undefined || run?.field.owner === owner) halt();
    },
    /** Ends it at once, with what is on screen. Leaving a cleanup is no cancel: the text is whole. */
    cancel: () => {
      queued = undefined;
      if (run) end(run, state().status === 'cleaning' ? 'stopped' : 'cancelled');
    },
    dismissFailure: () => set({ failure: undefined }),
  };
}
export type DictationSession = ReturnType<typeof dictationSession>;
