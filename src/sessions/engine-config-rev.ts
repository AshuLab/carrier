import { readEngineConfig } from '../config/engine-read.ts';
import { carrierHome } from '../config/places.ts';
import { contentRevision } from './offers.ts';

/**
 * The revision of the engine config (`getEngineConfig` answers it as `rev`, and a notice of the topic `engineConfig` carries it, ADR 0097): a digest of what the engine would load from `engine.json`, so it is the same after the host
 * restarts when nothing changed and a hand edit moves it. A file the engine would not load has the revision of what is wrong with it, so mending it moves it. Never throws: the change hub asks it after a write.
 */
export function engineConfigRev(folder = carrierHome()): string {
  try {
    return contentRevision(readEngineConfig(folder));
  } catch (error) {
    return contentRevision({ problem: error instanceof Error ? error.message : String(error) });
  }
}
