/** Fonts for code people install. A page cannot ask which there are, so each one is measured. */
const known = [
  'Berkeley Mono', 'Cascadia Code', 'Cascadia Mono', 'CommitMono', 'Consolas', 'Courier New', 'DejaVu Sans Mono', 'Dank Mono', 'Fira Code', 'Fira Mono', 'Geist Mono', 'Hack', 'IBM Plex Mono', 'Inconsolata', 'Input Mono', 'Iosevka',
  'JetBrains Mono', 'JetBrainsMono Nerd Font', 'FiraCode Nerd Font', 'Hack Nerd Font', 'MesloLGS NF', 'Liberation Mono', 'Maple Mono', 'Menlo', 'Monaco', 'Monaspace Argon', 'Monaspace Neon', 'MonoLisa', 'Operator Mono', 'PT Mono', 'Roboto Mono', 'SF Mono', 'Source Code Pro', 'Space Mono', 'Ubuntu Mono', 'Victor Mono',
];

/** The ones this machine has: text in one that is missing is as wide as in the font after it. */
export function codeFonts(): string[] {
  const drawing = document.createElement('canvas').getContext('2d');
  if (drawing === null) return [];
  const widthIn = (font: string) => {
    drawing.font = `72px ${font}`;
    return drawing.measureText('mmmmwwwwiiiill@#0Oo').width;
  };
  const others = ['serif', 'sans-serif'].map((other) => ({ other, width: widthIn(other) }));
  return known.filter((name) => others.every(({ other, width }) => widthIn(`"${name}", ${other}`) !== width)).sort((one, next) => one.localeCompare(next));
}
