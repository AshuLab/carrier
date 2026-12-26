import { createScopedLogger } from '@ashulab/universal-logger';
import type { Clock } from '../orchestration/clock.ts';
import type { Ear, Engine, Mouth } from './engines/engine.ts';
import type { ModelStore } from './models/store.ts';
import { AudioRefused } from './refused.ts';

const log = createScopedLogger('audio');

const unloadAfterMs = 5 * 60_000;

/** A use of a loaded model: `ready` rejects `audio.couldNotLoad` (or what the store refuses); `release` once, when done. */
export type Use<T> = { ready: Promise<T>; release(): void };

/** Runs one thing at a time, in the order asked. */
function inTurn() {
  let last: Promise<unknown> = Promise.resolve();
  return <T>(run: () => Promise<T>): Promise<T> => {
    const result = last.then(run);
    last = result.catch(() => {});
    return result;
  };
}

type Model = Ear | Mouth;
type Entry = { users: number; keepers: number; loading: Promise<Model>; cancel?: () => void };

// the model's own release waits for the call in flight: native code must not lose it under its feet
function earInTurn(ear: Ear): Ear {
  const turn = inTurn();
  return {
    write: (samples, language) => turn(() => ear.write(samples, language)),
    release: () => void turn(async () => ear.release()),
  };
}

function mouthInTurn(mouth: Mouth): Mouth {
  const turn = inTurn();
  return {
    rate: mouth.rate,
    say: (what, made, signal) => turn(async () => void (signal.aborted || (await mouth.say(what, made, signal)))),
    release: () => void turn(async () => mouth.release()),
  };
}

/** The models in memory: each loaded once however many ask, shared, and let go a while after its last use when nobody keeps it. `changed` is told when `inUse` of one changes. */
export function loadedModels({ store, engines, clock, changed = () => {} }: { store: ModelStore; engines: Record<string, Engine>; clock: Clock; changed?: () => void }) {
  const entries = new Map<string, Entry>();

  const load = async (id: string): Promise<Model> => {
    const model = store.find(id);
    const folder = store.folder(id);
    try {
      const engine = engines[model.engine]!;
      return model.does === 'hears' ? earInTurn(await engine.ear(model, folder)) : mouthInTurn(await engine.mouth(model, folder));
    } catch (error) {
      log.error(`the model ${id} could not be loaded`, error);
      if (error instanceof AudioRefused) throw error;
      throw new AudioRefused('audio.couldNotLoad', `The model ${model.name} could not be loaded: ${(error as Error).message}`, { model: model.name, detail: (error as Error).message });
    }
  };

  const drop = (id: string) => {
    const entry = entries.get(id);
    if (entry === undefined) return;
    entries.delete(id);
    entry.cancel?.();
    void entry.loading.then((model) => model.release()).catch((error) => log.debug(`nothing to release for ${id}`, error));
  };

  const entryOf = (id: string): Entry => {
    const known = entries.get(id);
    if (known !== undefined) return known;
    const made: Entry = { users: 0, keepers: 0, loading: load(id) };
    // one that failed may be asked for again
    made.loading.catch(() => void (entries.get(id) === made && entries.delete(id)));
    entries.set(id, made);
    return made;
  };
  const dropLater = (id: string, entry: Entry) => {
    if (entry.users > 0 || entry.keepers > 0 || entries.get(id) !== entry) return;
    entry.cancel?.();
    entry.cancel = clock.after(unloadAfterMs, async () => drop(id));
  };

  const use = <T extends Model>(id: string): Use<T> => {
    const mine = entryOf(id);
    mine.cancel?.();
    if (mine.users++ === 0) changed();
    let released = false;
    return {
      ready: mine.loading as Promise<T>,
      release() {
        if (released) return;
        released = true;
        if (--mine.users > 0) return;
        dropLater(id, mine);
        changed();
      },
    };
  };

  /** Keeps it in memory with nobody using it, until what this returns is called. */
  const keep = (id: string) => {
    const mine = entryOf(id);
    mine.cancel?.();
    mine.keepers++;
    return () => {
      mine.keepers--;
      dropLater(id, mine);
    };
  };

  return {
    keep,
    ear: (id: string) => use<Ear>(id),
    mouth: (id: string) => use<Mouth>(id),
    inUse: (id: string) => (entries.get(id)?.users ?? 0) > 0,
    /** Lets go of one that nobody uses, before its files go. */
    drop,
    close: () => [...entries.keys()].forEach(drop),
  };
}
