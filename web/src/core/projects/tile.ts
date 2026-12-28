const lastPart = (path: string) => path.split('/').filter(Boolean).at(-1) ?? '';

/** What stands for a project with no mark: the first letter of its first three words, or the first two letters of its only one. */
export function initialsOf(name: string): string {
  const words = lastPart(name).split(/[-_ .]+/).filter(Boolean);
  const letters = words.length === 1 ? [...words[0]!].slice(0, 2) : words.slice(0, 3).map((word) => [...word][0]!);
  return letters.join('').toUpperCase() || '?';
}

/** Which of so many colors a folder has, by its name: the same one in every app (FNV-1a of 64 bits). */
export function colorIndexOf(path: string, count: number): number {
  let hash = 0xcbf29ce484222325n;
  for (const byte of new TextEncoder().encode(lastPart(path).toLowerCase())) hash = BigInt.asUintN(64, (hash ^ BigInt(byte)) * 0x100000001b3n);
  return Number(hash % BigInt(count));
}
