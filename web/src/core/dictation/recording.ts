import type { AskMachine } from '../../connection/machine.ts';
import { audioChoice } from '../../../../src/client/audio/choices.ts';
import { HEARD_RATE, type Speaker } from '../../../../src/client/audio/devices.ts';
import { decodeSound } from '../../../../src/client/audio/pcm.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';

/** The most sound in one request, in characters. */
const MOST = 700_000;
/** How long before what sounds ends the next piece is asked for. */
const AHEAD_MS = 5000;
const BYTES_PER_SECOND = HEARD_RATE * 2;

/** Sends the recording of a dictation, in the pieces it was heard in and as many at once as fit. */
export async function sendRecording(ask: AskMachine, dictationId: string, pieces: string[]): Promise<void> {
  let batch: string[] = [];
  let size = 0;
  for (const piece of pieces) {
    if (batch.length > 0 && size + piece.length > MOST) {
      await ask('addDictationAudio', { dictationId, sound: batch });
      [batch, size] = [[], 0];
    }
    batch.push(piece);
    size += piece.length;
  }
  if (batch.length > 0) await ask('addDictationAudio', { dictationId, sound: batch });
}

type PlayerState = { /** The dictation that is loaded. */ id?: string; isPlaying: boolean; /** In seconds. */ at: number; length?: number; problem?: Error };
/** Plays the recording of a dictation, one at a time. */
export function recordingPlayer({ ask, speaker, preferences }: { ask: AskMachine; speaker: Speaker; preferences: PreferencesStore }) {
  const { state, set, subscribe } = store<PlayerState>({ isPlaying: false, at: 0 });
  let current: { stop(): void } | undefined;

  const halt = () => {
    current?.stop();
    current = undefined;
  };
  const play = async (id: string) => {
    const from = state().id === id ? state().at : 0;
    halt();
    let isOver = false;
    let open: Awaited<ReturnType<Speaker>> | undefined;
    let wake = () => {};
    const mine = { stop: () => {
      isOver = true;
      clearInterval(clock);
      open?.close();
      wake();
    } };
    const wait = (ms: number) => new Promise<void>((done) => {
      wake = done;
      setTimeout(done, ms);
    });
    /** When the start of the recording would have sounded, once some of it does. */
    let since: number | undefined;
    const clock = setInterval(() => {
      if (since !== undefined) set({ at: Math.min(state().length ?? 0, Math.max(from, (Date.now() - since) / 1000)) });
    }, 100);
    current = mine;
    set({ id, isPlaying: true, at: from, problem: undefined, ...(state().id !== id && { length: undefined }) });
    try {
      open = await speaker(audioChoice(preferences.state(), 'output', 'dictation'));
      if (isOver) return open.close();
      let byte = Math.floor(from * HEARD_RATE) * 2;
      for (;;) {
        const { sound, bytes } = await ask('dictationAudio', { dictationId: id, from: byte });
        if (isOver) return;
        const samples = decodeSound(sound);
        set({ length: bytes / BYTES_PER_SECOND });
        open.play(samples, HEARD_RATE);
        since ??= (open.soundingSince() ?? Date.now()) - from * 1000;
        byte += samples.length * 2;
        const isLast = samples.length === 0 || byte >= bytes;
        await wait(Math.max(0, open.endsAt() - Date.now() - (isLast ? 0 : AHEAD_MS)));
        if (isOver) return;
        if (isLast) break;
      }
      halt();
      set({ isPlaying: false, at: 0 });
    } catch (error) {
      if (isOver) return;
      halt();
      set({ isPlaying: false, problem: error as Error });
    }
  };
  return {
    state,
    subscribe,
    /** From where it was left. */
    play,
    pause: () => {
      halt();
      set({ isPlaying: false });
    },
    seek: (seconds: number) => {
      const { id, isPlaying, length = 0 } = state();
      set({ at: Math.min(length, Math.max(0, seconds)) });
      if (id !== undefined && isPlaying) void play(id);
    },
    /** Its row closed, or it was deleted. */
    close: () => {
      halt();
      set({ id: undefined, isPlaying: false, at: 0, length: undefined, problem: undefined });
    },
  };
}
export type RecordingPlayer = ReturnType<typeof recordingPlayer>;
