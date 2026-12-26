import type { PreferencesStore } from '../preferences/preferences.ts';
import { LOCAL, type Host } from './hosts.ts';

export type HostChoice = 'notify.mutedHosts' | 'sidebar.foldedHosts' | 'sidebar.hiddenHosts';

/** The hosts of a choice: their ids with a comma between, as the preference keeps them. */
export const chosenHosts = (kept: string) => kept.split(',').filter((id) => id !== '');

/** Mutes, folds or hides a host, or not. This machine cannot be muted, and the ids of hosts that are gone leave with the change. */
export function setHostChoice(preferences: PreferencesStore, choice: HostChoice, hosts: Pick<Host, 'id'>[], id: string, on: boolean): void {
  const now = new Set(chosenHosts(preferences.state()[choice]));
  if (on) now.add(id);
  else now.delete(id);
  preferences.set(choice, hosts.map((host) => host.id).filter((one) => now.has(one) && (choice !== 'notify.mutedHosts' || one !== LOCAL)).sort().join(','));
}
