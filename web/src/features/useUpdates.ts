import { useEffect, useState } from 'react';
import type { Updates } from '../core/updates/updates.ts';

/** The updates of the desktop app, once it said that it updates itself. */
export function useUpdates(found?: Promise<Updates | undefined>): Updates | undefined {
  const [updates, setUpdates] = useState<Updates>();
  useEffect(() => void found?.then(setUpdates), [found]);
  return updates;
}
