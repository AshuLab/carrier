/** What this client keeps between visits, by key: the browser's own storage. */
export type Memory = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>;

/** Keeps something the person can do without, as the last host: a full storage loses it and stops nothing. */
export function remember(memory: Pick<Memory, 'setItem'>, key: string, value: string): void {
  try {
    memory.setItem(key, value);
  } catch {
    // the page goes on without it
  }
}
