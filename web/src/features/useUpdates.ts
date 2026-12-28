import { useEffect, useState } from 'react';
import type { Updates } from '../core/updates/updates.ts';

/** The updates of the desktop app: null when it does not update itself, and undefined until it says. */
export function useUpdates(found?: Promise<Updates | undefined>): Updates | null | undefined {
  const [updates, setUpdates] = useState<Updates | null>();
  useEffect(() => void found?.then((updates) => setUpdates(updates ?? null)), [found]);
  return updates;
}
