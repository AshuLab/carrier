// Fills a file icon set of Resources from its unpacked package: the theme's manifest cut to what the app looks up
// (icons.json: files by extension and name, folders by name), the SVGs that table names (each under its icon's name), a
// `_light` twin for those the theme draws differently on a light background, and the licence. Open folders are left out:
// the app has no tree to open. Each folder's SOURCE.txt says where the package comes from.
// Usage: node scripts/update-file-icons.mjs material <unpacked>/package
//        node scripts/update-file-icons.mjs catppuccin <unpacked>/extension
//        node scripts/update-file-icons.mjs symbols <unpacked>/vscode-symbols-<commit>
//        node scripts/update-file-icons.mjs charmed <unpacked>/extension
import { copyFileSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, resolve, sep } from "node:path";

const sets = {
  // its light icons are in the same manifest, named `<icon>_light`
  material: { folder: "FileIcons", licence: "LICENSE", dark: "dist/material-icons.json" },
  // each flavour is a manifest of its own with the same icon names: Mocha is the dark one, Latte the light one
  catppuccin: { folder: "CatppuccinIcons", licence: "LICENSE.txt", dark: "dist/mocha/theme.json", light: "dist/latte/theme.json" },
  // one flavour, on any background
  symbols: { folder: "SymbolsIcons", licence: "LICENSE", dark: "src/symbol-icon-theme.json" },
  // like Catppuccin, a manifest per flavour; its Soft and Warm ones are left out
  charmed: { folder: "CharmedIcons", licence: "LICENSE.md", dark: "dist/themes/base/theme.json", light: "dist/themes/light/theme.json" },
};
// A theme leaves some files to the editor's language detection (`languageIds`). The app has none, so these are the
// extensions and names VS Code gives each language; what a theme says of an extension or a name wins.
const languages = {
  bat: { extensions: ["bat", "cmd"] },
  c: { extensions: ["c", "h"] },
  clojure: { extensions: ["clj"] },
  cpp: { extensions: ["cpp", "cc", "hpp"] },
  diff: { extensions: ["diff", "patch"] },
  html: { extensions: ["html", "htm"] },
  ini: { extensions: ["ini", "cfg", "conf"] },
  javascript: { extensions: ["js", "mjs", "cjs"] },
  // an own icon for a dialect of JSON comes first; a theme without one draws it as JSON
  json5: { extensions: ["json5"] },
  jsonc: { extensions: ["jsonc"] },
  jsonl: { extensions: ["jsonl"] },
  json: { extensions: ["json", "jsonc", "json5", "jsonl"] },
  log: { extensions: ["log"] },
  makefile: { names: ["makefile"] },
  markdown: { extensions: ["md"] },
  "objective-c": { extensions: ["m"] },
  "objective-cpp": { extensions: ["mm"] },
  perl: { extensions: ["pl"] },
  php: { extensions: ["php"] },
  properties: { extensions: ["properties", "ini"] },
  restructuredtext: { extensions: ["rst"] },
  ruby: { extensions: ["rb"], names: ["gemfile", "podfile"] },
  shellscript: { extensions: ["sh", "bash", "zsh", "command"], names: [".bashrc", ".zshrc", ".zprofile", ".profile"] },
  typescript: { extensions: ["ts", "mts", "cts"] },
  vue: { extensions: ["vue"] },
  yaml: { extensions: ["yml", "yaml"] },
};
const [name, source] = process.argv.slice(2);
const set = sets[name];
if (!set || !source) throw new Error(`usage: node scripts/update-file-icons.mjs <${Object.keys(sets).join("|")}> <unpacked package>`);
const root = resolve(source);
const target = join(import.meta.dirname, "../../apple/Sources/CarrierCore/Resources", set.folder);

const theme = (path) => {
  const manifest = JSON.parse(readFileSync(join(root, path), "utf8"));
  // An icon's file is not always called as the icon (`*.clone.svg`): the manifest says which. It stays inside the package.
  const file = (icon) => {
    const definition = manifest.iconDefinitions[icon];
    if (!definition) return undefined;
    const found = resolve(root, dirname(path), definition.iconPath);
    if (!found.startsWith(root + sep)) throw new Error(`icon outside the package: ${definition.iconPath}`);
    return found;
  };
  return { manifest, file };
};
const dark = theme(set.dark);
const light = set.light ? theme(set.light) : undefined;

// The app looks names up in lower case; where two keys differ only by case, the lower-case one wins.
const lowered = (table) =>
  Object.fromEntries(
    Object.entries(table)
      .sort(([a], [b]) => Number(a === a.toLowerCase()) - Number(b === b.toLowerCase()))
      .map(([key, icon]) => [key.toLowerCase(), icon])
      .sort(([a], [b]) => (a < b ? -1 : 1)),
  );
const fileExtensions = lowered(dark.manifest.fileExtensions);
const fileNames = lowered(dark.manifest.fileNames);
for (const [language, { extensions = [], names = [] }] of Object.entries(languages)) {
  const icon = dark.manifest.languageIds?.[language];
  if (!icon) continue;
  for (const extension of extensions) fileExtensions[extension] ??= icon;
  for (const file of names) fileNames[file] ??= icon;
}
const table = { fileExtensions, fileNames, folder: dark.manifest.folder, folderNames: lowered(dark.manifest.folderNames) };

const files = new Map();
const named = [table.fileExtensions, table.fileNames, table.folderNames].flatMap((entries) => Object.values(entries));
for (const icon of new Set([table.folder, ...named])) {
  // A name becomes a file name, so nothing but what an icon is called.
  if (!/^[\w.-]+$/.test(icon)) throw new Error(`unexpected icon name: ${icon}`);
  const own = dark.file(icon);
  if (!own) throw new Error(`the manifest names an icon it does not define: ${icon}`);
  files.set(icon, own);
  const twin = light ? light.file(icon) : dark.file(`${icon}_light`);
  if (twin) files.set(`${icon}_light`, twin);
}

mkdirSync(target, { recursive: true });
for (const file of readdirSync(target)) {
  if (file.endsWith(".svg")) rmSync(join(target, file));
}
for (const [icon, file] of files) copyFileSync(file, join(target, `${icon}.svg`));
copyFileSync(join(root, set.licence), join(target, "LICENSE"));
writeFileSync(join(target, "icons.json"), `${JSON.stringify(table, null, 1)}\n`);
const count = (entries) => Object.keys(entries).length;
console.log(`${files.size} icons, ${count(fileExtensions)} extensions, ${count(fileNames)} file names, ${count(table.folderNames)} folder names`);
