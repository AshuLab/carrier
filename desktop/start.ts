// Opens the app from this clone. macOS takes the name in the Dock and the menu bar from the program's bundle, so on a Mac it runs from a copy of Electron's that says Carrier Dev Electron.
import { execFileSync, spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { microphoneWords } from './microphone.ts';

const folder = import.meta.dirname;
const electron = createRequire(import.meta.url)('electron') as unknown as string;

function namedCopy(): string {
  const bundle = join(folder, 'dist', 'Carrier Dev Electron.app'); // each build takes it away, and a new Electron with it
  execFileSync('rm', ['-rf', bundle]);
  execFileSync('cp', ['-cR', join(electron, '..', '..', '..'), bundle]); // a clone: it takes no time and no space
  const facts = { CFBundleName: 'Carrier Dev Electron', CFBundleDisplayName: 'Carrier Dev Electron', CFBundleIdentifier: 'dev.ashulab.carrier.desktop.dev', NSMicrophoneUsageDescription: microphoneWords };
  for (const [key, value] of Object.entries(facts)) execFileSync('plutil', ['-replace', key, '-string', value, join(bundle, 'Contents', 'Info.plist')]);
  execFileSync('sips', ['-s', 'format', 'icns', join(folder, 'assets', 'icon-dev.png'), '--out', join(bundle, 'Contents', 'Resources', 'electron.icns')], { stdio: 'ignore' });
  return join(bundle, 'Contents', 'MacOS', 'Electron');
}

const app = spawn(process.platform === 'darwin' ? namedCopy() : electron, [folder], { stdio: 'inherit' });
for (const signal of ['SIGINT', 'SIGTERM'] as const) process.on(signal, () => app.kill(signal));
app.on('exit', (code) => process.exit(code ?? 1));
