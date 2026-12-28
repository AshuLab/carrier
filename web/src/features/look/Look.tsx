import { useMemo, useSyncExternalStore, type ReactNode } from 'react';
import { PieceLook } from '@/components/look';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';

/** Gives every piece the icons and the shapes the person chose. */
export function Look({ preferences, children }: { preferences: PreferencesStore; children: ReactNode }) {
  const { 'appearance.iconSet': icons, 'appearance.fileIconSet': files, 'appearance.statesByShape': shapes, 'chat.diffStyle': diffs } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const look = useMemo(() => ({ icons: icons === 'lucide' ? icons : 'tabler' as const, files, shapes, diffs }), [icons, files, shapes, diffs]);
  return <PieceLook value={look}>{children}</PieceLook>;
}
