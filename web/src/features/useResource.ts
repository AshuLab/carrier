import { useEffect, useSyncExternalStore } from 'react';
import type { Resource } from '../core/base/resource.ts';

/** What a reading holds, read while this is on screen. The reading must be the same one at each render (`useMemo`). */
export function useResource<Value>(reading: Resource<Value>) {
  useEffect(() => {
    reading.start();
    return reading.stop;
  }, [reading]);
  return useSyncExternalStore(reading.subscribe, reading.state);
}
