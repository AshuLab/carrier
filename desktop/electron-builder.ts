import type { Configuration } from 'electron-builder';
import { version } from '../package.json';
import { microphoneWords } from './microphone.ts';

// The Linux installers (`scripts/build-desktop.sh`) and the app of the Mac's disk image (`scripts/build-desktop-mac.sh`, which signs it). CARRIER_ENGINE_DIR is the folder that `scripts/build-engine-aot.sh` made for the same architecture.
const engine = process.env.CARRIER_ENGINE_DIR;
if (engine === undefined) throw new Error('CARRIER_ENGINE_DIR is not set: the app carries a Carrier inside');

export default {
  appId: 'dev.ashulab.carrier.desktop',
  productName: 'Carrier',
  extraMetadata: { version, description: 'Run coding agents on your machines and follow them', homepage: 'https://github.com/AshuLab/carrier', author: 'AshuLab', license: 'MIT', desktopName: 'carrier-desktop.desktop' },
  directories: { output: 'release' },
  files: ['dist/main.js', 'dist/preload.cjs', 'assets', '!assets/icon-dev.png', '!node_modules'],
  extraResources: [{ from: engine, to: 'carrier' }], // with its LICENSE and THIRD-PARTY-NOTICES.md
  artifactName: 'Carrier-${version}-${arch}.${ext}',
  // the list of a release (latest-linux.yml), which the app reads to update itself; the files are put there by the release
  publish: { provider: 'generic', url: 'https://github.com/AshuLab/carrier/releases/latest/download', useMultipleRangeRequest: false },
  // nobody runs a script of theirs with what the person let this app do (the microphone, Accessibility)
  electronFuses: { runAsNode: false, enableNodeOptionsEnvironmentVariable: false, enableNodeCliInspectArguments: false },
  npmRebuild: false, // the bundle holds all it needs
  toolsets: { appimage: '1.0.3' }, // the older one needs FUSE 2, which Ubuntu no longer has, and turns the sandbox off
  mac: { identity: null, icon: '../macos/Resources/Compiled/AppIcon/AppIcon.icns', category: 'public.app-category.developer-tools', extendInfo: { NSMicrophoneUsageDescription: microphoneWords } },
  linux: {
    target: ['AppImage', 'deb'],
    executableName: 'carrier-desktop', // `carrier` is the command line
    icon: 'assets/icon.png',
    category: 'Development',
    syncDesktopName: true,
    maintainer: 'AshuLab <AshuLab@users.noreply.github.com>',
  },
  appImage: { artifactName: 'Carrier-${arch}.${ext}' }, // no version: an update keeps the name of the file
  deb: { packageName: 'carrier-desktop' },
} satisfies Configuration;
