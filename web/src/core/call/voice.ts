import type { CallAudio } from './engine.ts';

export type Line = { text: string; /** Said by the agent, and not by the call itself. */ answer: boolean };

/** What the call says, a sentence after another. When the person takes the word, what was not said is kept until it is known whether they said something. */
export function callVoice(audio: CallAudio, on: { /** The agent is heard. */ answering(): void; failed(cause: Error): void }) {
  let queue: Line[] = [];
  let held: Line[] | undefined;
  let making: Line | undefined;
  let sounding: { line: Line; until: number }[] = [];
  /** Moves when the person takes the word: a sentence that was being made is of no use then. */
  let round = 0;

  const soundingNow = () => sounding.filter(({ until }) => until > Date.now()).map(({ line }) => line);
  const unsaid = () => held ?? [...soundingNow(), ...(making ? [making] : []), ...queue];
  const next = async () => {
    if (making !== undefined || queue.length === 0) return;
    const mine = round;
    const line = queue.shift()!;
    making = line;
    try {
      const until = await audio.say(line.text, () => void (mine === round && line.answer && on.answering()));
      if (mine === round) sounding = [...sounding.filter((one) => one.until > Date.now()), { line, until }];
    } catch (error) {
      if (mine === round) on.failed(error as Error);
    }
    if (mine !== round) return;
    making = undefined;
    void next();
  };
  const hush = () => {
    round++;
    [queue, sounding, making] = [[], [], undefined];
    audio.hush();
  };

  return {
    unsaid,
    hush,
    isHeld: () => held !== undefined,
    /** The person took the word. */
    hold: () => {
      if (held !== undefined) return;
      const rest = unsaid();
      hush();
      held = rest;
    },
    /** It was a noise or a word of attention: the voice goes on, from the sentence it was cut in. */
    goOn: () => {
      audio.duck(false);
      queue = [...(held ?? []), ...queue];
      held = undefined;
      void next();
    },
    /** The person said something else: what was not said is not said any more. */
    drop: () => {
      hush();
      held = undefined;
      audio.duck(false);
    },
    /** Something of the call's own. */
    say: (text: string) => {
      queue.push({ text, answer: false });
      void next();
    },
    /** What the agent answers; while the person talks it waits with the rest. */
    answer: (sentences: string[]) => {
      (held ?? queue).push(...sentences.map((text) => ({ text, answer: true })));
      void next();
    },
    isSounding: () => audio.soundingSince() !== undefined,
    /** There is something to say that does not sound yet. */
    isDue: () => making !== undefined || queue.length > 0,
    /** The sentence that sounds. */
    line: () => soundingNow()[0] ?? (audio.soundingSince() === undefined ? undefined : making),
  };
}
