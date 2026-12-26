import { expect, test, vi } from 'vitest';
import { startOnOpen } from './start-on-open.ts';

const opening = (wants = true) => {
  const kept = new Map<string, string>();
  const start = vi.fn();
  return { start, look: startOnOpen({ tab: { getItem: (key) => kept.get(key) ?? null, setItem: (key, value) => void kept.set(key, value) }, wants: () => wants, start }) };
};
const stopped = { is: 'stopped', standing: { is: 'ready' }, isRead: true } as const;

test('Fleet starts once, when it is known to be stopped and to have what it needs', () => {
  const { look, start } = opening();
  look({ is: 'connecting', standing: { is: 'unknown' }, isRead: false });
  look({ ...stopped, isRead: false });
  look({ ...stopped, standing: { is: 'unknown' } });
  expect(start).not.toHaveBeenCalled();
  look(stopped);
  look(stopped);
  expect(start).toHaveBeenCalledOnce();
});

test('it does not start when it ran at first, when it lacks something or when the person does not want it', () => {
  const ran = opening();
  ran.look({ is: 'running', standing: { is: 'running' }, isRead: true });
  ran.look(stopped); // the person stopped it
  const lacks = opening();
  lacks.look({ ...stopped, standing: { is: 'missing', what: ['repos'] } });
  lacks.look(stopped);
  const unwanted = opening(false);
  unwanted.look(stopped);
  for (const { start } of [ran, lacks, unwanted]) expect(start).not.toHaveBeenCalled();
});
