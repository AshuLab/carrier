import { createScopedLogger } from '@ashulab/universal-logger';
import { BLOCK, HEARING_RATE, type Detector, type Ear } from '../engines/engine.ts';
import type { Heard } from '../replies.ts';
import { behind, failure, longestWaiting, textOf, type Hearing } from './hearing.ts';

const log = createScopedLogger('audio');

// The port of the Mac's `CallListener` (macos/Sources/Carrier/Platform/CallListener.swift): where the person starts and stops talking, and what they said.

// shortcut: a fixed silence ends the turn, so a long pause to think cuts it; an end-of-turn model (intonation) if people are cut
const silenceToEnd = Math.ceil((0.5 * HEARING_RATE) / BLOCK);
/** Speech blocks in a quarter of a second: `talking` comes each time there is that much more, from half a second on. */
const often = Math.round((0.25 * HEARING_RATE) / BLOCK);
/** A television talks without a pause. */
const longestTurn = 60 * HEARING_RATE;
/** What is read again while the person talks over the voice. */
const recent = 8 * HEARING_RATE;
/** Blocks kept from before the first of speech. */
const preroll = Math.ceil((0.5 * HEARING_RATE) / BLOCK);

const join = (blocks: Float32Array[]) => {
  const all = new Float32Array(blocks.length * BLOCK);
  blocks.forEach((block, at) => all.set(block, at * BLOCK));
  return all;
};

type Options = { ear: Promise<Ear>; detector: Detector; language: string | null; tell: (heard: Heard) => void };

export function call({ ear, detector, language, tell }: Options): Hearing {
  const block = new Float32Array(BLOCK);
  let filled = 0;
  let before: Float32Array[] = [];
  let turn: Float32Array[] | undefined;
  let voiced = 0;
  let quiet = 0;
  let following = false;
  let over = false;
  let finishing = false;
  /** Turns that ended and wait for the model, and how much sound they are. */
  const turns: Float32Array[] = [];
  let waiting = 0;
  let running = false;
  /** Moves when what was heard is forgotten, so what was being read then does not bring it back. */
  let age = 0;

  const write = async (samples: Float32Array, told: (text: string) => Heard | undefined) => {
    running = true;
    const mine = age;
    try {
      const words = await (await ear).write(samples, language);
      running = false;
      if (over) return;
      const heard = mine === age ? told(textOf(words)) : undefined;
      if (heard !== undefined) tell(heard);
      advance();
    } catch (error) {
      if (over) return;
      over = true;
      log.error('a turn of a call could not be heard', { kind: (error as Error).name });
      tell(failure('it failed while hearing'));
    }
  };

  const advance = () => {
    if (over || running) return;
    const said = turns.shift();
    if (said !== undefined) {
      waiting -= said.length;
      void write(said, (text) => (text === '' ? { is: 'nothing' } : { is: 'said', text }));
    } else if (finishing) {
      over = true;
      tell({ is: 'ended' });
    }
  };

  const close = () => {
    const said = join(turn!);
    turn = undefined;
    turns.push(said);
    waiting += said.length;
    advance();
  };

  const take = (heard: Float32Array) => {
    const speech = detector.isSpeech(heard);
    if (turn === undefined && speech) {
      turn = [...before];
      voiced = quiet = 0;
      tell({ is: 'began' });
    }
    turn?.push(heard);
    before = [...before.slice(1 - preroll), heard];
    if (turn === undefined) return;
    if (speech) {
      quiet = 0;
      voiced++;
      // skipped while the model is busy: what is read next has this sound too
      if (following && running === false && voiced >= 2 * often && voiced % often === 0) {
        void write(join(turn).slice(-recent), (text) => ({ is: 'talking', text }));
      }
    } else quiet++;
    if (quiet >= silenceToEnd) close();
    else if (turn.length * BLOCK >= longestTurn) {
      close();
      detector.reset();
    }
  };

  return {
    hear(samples) {
      for (let at = 0; at < samples.length && over === false && finishing === false; ) {
        const taken = samples.subarray(at, at + BLOCK - filled);
        block.set(taken, filled);
        filled += taken.length;
        at += taken.length;
        if (filled === BLOCK) {
          filled = 0;
          take(block.slice());
          if (waiting > longestWaiting) {
            over = true;
            tell(behind);
          }
        }
      }
    },
    finish() {
      finishing = true;
      if (turn !== undefined) close();
      advance();
    },
    leave: () => void (over = true),
    follow: (on) => void (following = on),
    forget() {
      age++;
      filled = waiting = 0;
      before = [];
      turn = undefined;
      turns.length = 0;
      detector.reset();
    },
  };
}
