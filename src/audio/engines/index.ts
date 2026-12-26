import type { DetectorFrom, Engine } from './engine.ts';
import { loadDetector } from './sherpa/detector.ts';
import { loadEar } from './sherpa/ear.ts';
import { loadMouth } from './sherpa/mouth.ts';

/** By the name a model's entry says in `engine`. */
export const engines: Record<string, Engine> = { sherpa: { ear: loadEar, mouth: loadMouth } };

export const detectorFrom: DetectorFrom = loadDetector;
