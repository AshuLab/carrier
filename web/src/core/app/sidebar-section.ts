import type { PreferencesStore } from '../preferences/preferences.ts';
import type { Navigation, Place } from './navigation.ts';

export type SidebarSectionName = 'sessions' | 'carrier' | 'archive' | 'snoozed';
/** The one that is unfolded; an unknown one is Sessions. */
export const openSection = (preferences: PreferencesStore): SidebarSectionName => {
  const kept = preferences.state()['sidebar.open'];
  return kept === 'carrier' || kept === 'archive' || kept === 'snoozed' ? kept : 'sessions';
};
/** The section of a place: Usage and Settings have none, and a session leaves open the list it was chosen from. */
export function sectionOf({ view, session }: Pick<Place, 'view' | 'session'>, now: SidebarSectionName): SidebarSectionName {
  if (view === 'usage' || view === 'settings') return now;
  if (view === 'fleet') return 'carrier';
  if (view === 'archive') return 'archive';
  return session !== undefined && now !== 'carrier' ? now : 'sessions';
}
/** Unfolds the section of each place the person goes to. */
export function followSections(where: Navigation, preferences: PreferencesStore): () => void {
  const follow = () => {
    const now = openSection(preferences);
    const next = sectionOf(where.state(), now);
    if (next !== now) preferences.set('sidebar.open', next);
  };
  follow();
  return where.subscribe(follow);
}
