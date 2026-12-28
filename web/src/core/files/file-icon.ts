/** Which file has which icon, by its name or its extension: `icons.json` of a set. */
export type FileIconTable = { fileExtensions: Record<string, string>; fileNames: Record<string, string>; folderNames: Record<string, string>; /** The icon of a folder with no icon of its own. */ folder: string };

const nameIn = (names: Record<string, string>, name: string) => (Object.hasOwn(names, name) ? names[name] : undefined);

/** The icon of a path in a set, the rules of the Mac app's; a path that ends in `/` is a folder. */
export function fileIconName(path: string, { fileExtensions, fileNames, folderNames, folder }: FileIconTable): string | undefined {
  const parts = path.toLowerCase().split('/').filter((part) => part !== '');
  const name = parts.at(-1);
  if (name === undefined) return undefined;
  if (path.endsWith('/')) return nameIn(folderNames, name) ?? folder;
  // a few are known with their folder (`.github/dependabot.yml`), which says more than the name alone
  const known = (parts.length > 1 ? nameIn(fileNames, parts.slice(-2).join('/')) : undefined) ?? nameIn(fileNames, name);
  if (known !== undefined) return known;
  // the longest extension first: `a.test.ts` is a test before it is TypeScript
  for (let dot = name.indexOf('.'); dot !== -1; dot = name.indexOf('.', dot + 1)) {
    const icon = nameIn(fileExtensions, name.slice(dot + 1));
    if (icon !== undefined) return icon;
  }
  return undefined;
}
