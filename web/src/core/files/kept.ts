import { remember, type Memory } from '../base/memory.ts';
import type { FilePlace } from './visits.ts';

// How the files of each session were left, so they open the same.

export type KeptExplorer = { isOpen: boolean; expanded: string[]; shown?: FilePlace; tab?: 'file' | 'changes' };
const KEY = 'carrier.explorers';
const MOST = 50;

function all(memory: Pick<Memory, 'getItem'>): Record<string, KeptExplorer> {
  try {
    const kept: unknown = JSON.parse(memory.getItem(KEY) ?? '{}');
    return typeof kept === 'object' && kept !== null ? (kept as Record<string, KeptExplorer>) : {};
  } catch {
    return {};
  }
}
const isText = (value: unknown): value is string => typeof value === 'string';

export function keptExplorer(memory: Pick<Memory, 'getItem'>, sessionId: string): KeptExplorer {
  const kept: Partial<KeptExplorer> | undefined = all(memory)[sessionId];
  const shown = kept?.shown;
  return {
    isOpen: kept?.isOpen === true,
    expanded: Array.isArray(kept?.expanded) ? kept.expanded.filter(isText) : [],
    ...(isText(shown?.path) && { shown: { path: shown.path, folder: shown.folder === true, ...(typeof shown.line === 'number' && { line: shown.line }) } }),
    ...((kept?.tab === 'file' || kept?.tab === 'changes') && { tab: kept.tab }),
  };
}
/** The last ones used stay, the rest are forgotten. */
export function keepExplorer(memory: Memory, sessionId: string, explorer: KeptExplorer): void {
  const { [sessionId]: _, ...others } = all(memory);
  remember(memory, KEY, JSON.stringify(Object.fromEntries([...Object.entries(others).slice(1 - MOST), [sessionId, explorer]])));
}
