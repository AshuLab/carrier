import { createScopedLogger } from '@ashulab/universal-logger';
import type { Ear } from '../engines/engine.ts';
import type { HearingModel } from '../models/model.ts';
import type { Heard } from '../replies.ts';
import { chunkPolicy, type Pass } from './chunk-policy.ts';
import { behind, failure, longestWaiting, type Hearing } from './hearing.ts';

const log = createScopedLogger('audio');

type Options = { ear: Promise<Ear>; language: string | null; partial: HearingModel['partial']; tell: (heard: Heard) => void };

/** One text that grows while the person talks (`chunked`), or comes once at the end (`atTheEnd`). Its passes never overlap. */
export function dictation({ ear, language, partial, tell }: Options): Hearing {
  const policy = chunkPolicy(partial === 'chunked');
  let running = false;
  let over = false;
  let shown = '';

  const end = (...last: Heard[]) => {
    over = true;
    last.forEach(tell);
  };

  const run = async (pass: Pass) => {
    running = true;
    try {
      const words = await (await ear).write(pass.samples, language);
      running = false;
      if (over) return;
      policy.finish(pass, words);
      advance();
    } catch (error) {
      if (over) return;
      log.error('a dictation pass failed', { kind: (error as Error).name });
      end(failure('it failed while hearing'));
    }
  };

  const advance = () => {
    if (over) return;
    if (running === false) {
      const pass = policy.nextPass();
      if (pass !== undefined) void run(pass);
    }
    if (policy.complete) return end({ is: 'final', text: policy.text }, { is: 'ended' });
    const heard: Heard = { is: 'partial', firm: policy.firmText, tentative: policy.tentativeText };
    const now = JSON.stringify(heard);
    if (policy.text !== '' && now !== shown) {
      shown = now;
      tell(heard);
    }
  };

  return {
    hear(samples) {
      if (over) return;
      policy.add(samples);
      if (policy.backlog > longestWaiting) return end(behind);
      advance();
    },
    finish() {
      policy.end();
      advance();
    },
    leave: () => void (over = true),
    follow: () => {},
    forget: () => {},
  };
}
