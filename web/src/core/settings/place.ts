import type { SettingsPage } from '../preferences/capabilities.ts';

/** A page of Settings and what is open in it (a role, a repository), as one text for the place the person is at. */
export const settingsPath = (page: SettingsPage, ...inside: string[]) => [page, ...inside].map(encodeURIComponent).join('/');

/** The page of a place, or the first of the ones there are here. */
export function settingsAt(path: string | undefined, pages: SettingsPage[]): { page: SettingsPage; inside: string[] } {
  const [name, ...inside] = (path ?? '').split('/');
  const page = pages.find((one) => one === name);
  if (page === undefined) return { page: pages[0]!, inside: [] };
  try {
    return { page, inside: inside.map(decodeURIComponent) };
  } catch {
    return { page, inside: [] };
  }
}
