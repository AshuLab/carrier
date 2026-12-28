import { createContext } from 'react';
import type { Preferences } from '../../../src/client/preferences/preferences.ts';

/** What the pieces are drawn with, as the person chose it. SF Symbols are the Mac's own, so here there are two sets. */
export const PieceLook = createContext<{ icons: 'tabler' | 'lucide'; files: Preferences['appearance.fileIconSet']; /** A state has its own shape and not only its color. */ shapes: boolean; /** What changed in a file, in one column or side by side. */ diffs: Preferences['chat.diffStyle'] }>({ icons: 'tabler', files: 'material', shapes: false, diffs: 'unified' });
