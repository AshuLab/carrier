import { execFileSync } from 'node:child_process';
import { createPrivateKey, createPublicKey, generateKeyPairSync, sign } from 'node:crypto';
import { chmodSync, copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, it, onTestFinished } from 'vitest';

// The release has no unit seam of its own (docs/specs/carrier-updates-itself.md): its seam is the workflow's dry run. These tests cover what the dry run cannot,
// the order of the publishing as the workflow states it and the two scripts that decide what is published and what the cask declares.
const scripts = join(import.meta.dirname, '../../.github/scripts');
const workflow = readFileSync(join(import.meta.dirname, '../../.github/workflows/release.yml'), 'utf8');
const seed = join(import.meta.dirname, '../../.github/homebrew/carrier-cask.rb');

// The workflow's jobs by id, each with its `needs` and its steps. Read as text: there is no YAML parser in the project and the file's layout is fixed.
const jobs = Object.fromEntries(
  workflow
    .slice(workflow.indexOf('\njobs:\n') + 7)
    .split(/\n(?=  [a-z][\w-]*:\n)/)
    .filter((text) => /^ {2}[a-z][\w-]*:$/m.test(text))
    .map((text) => {
      const body = text.includes('    steps:') ? text.slice(text.indexOf('    steps:')) : '';
      return [
        /^ {2}([a-z][\w-]*):$/m.exec(text)?.[1] ?? '',
        {
          needs: /^ {4}needs: \[?([^\]\n]*)\]?$/m.exec(text)?.[1]?.split(', ') ?? [],
          steps: body
            .split(/\n {6}- /)
            .slice(1)
            .map((step) => ({
              name: /^(?:(?:uses: .*|&\S+)\n\s+)?name: (.*)$/m.exec(step)?.[1] ?? '',
              guarded: step.includes("if: env.DRY_RUN != 'true'"),
              text: step,
            })),
        },
      ];
    }),
);
const release = jobs['release'];

describe('release.yml', () => {
  it('publishes in the order npm, draft, tap, appcast, publish and no other', () => {
    const published = Object.entries(jobs).flatMap(([job, { steps }]) => steps.filter((step) => step.guarded).map((step) => `${job}: ${step.name}`));
    expect(published).toEqual([
      'npm: Publish to npm',
      'release: Tap',
      'release: GitHub Release as a draft',
      'release: Push the formula and the cask to the tap',
      'release: Attach the appcasts',
      'release: Publish the release',
      'desktop-release: Attach the desktop app',
    ]);
  });

  it('waits for every other job before the draft, the tap and the feed, but for the desktop app, which comes last and holds nothing back', () => {
    const desktop = ['desktop', 'desktop-release'];
    expect(release?.needs.toSorted()).toEqual(Object.keys(jobs).filter((job) => job !== 'release' && desktop.includes(job) === false).toSorted());
    expect(jobs['desktop-release']?.needs.toSorted()).toEqual(['desktop', 'pack', 'release']);
  });

  it('holds npm back for the engine checks, and not for the app or the formula', () => {
    expect(jobs['npm']?.needs.toSorted()).toEqual(['pack', 'verify']);
  });

  it('builds the formula from the server tarballs, and not from the npm package (ADR 0108)', () => {
    expect(jobs['formula']?.needs.toSorted()).toEqual(['pack', 'server']);
    expect(workflow).toContain('fill "https://github.com/AshuLab/carrier/releases/download/v$VERSION" > formula/carrier.rb');
    expect((jobs['formula']?.steps ?? []).map((step) => step.text).join('\n')).not.toContain('registry.npmjs.org');
  });

  it('decides the dry run once, for every job', () => {
    expect(workflow).toMatch(/^env:\n(?: {2}.*\n)*? {2}DRY_RUN: /m);
  });

  it('keeps every step that publishes, drafts included, out of a dry run', () => {
    const publishing = /gh release|github-release\.sh|pnpm publish|npm publish|git push/;
    const unguarded = Object.entries(jobs).flatMap(([job, { steps }]) =>
      steps.filter((step) => !step.guarded && publishing.test(step.text.replace(/^ *#.*$/gm, ''))).map((step) => `${job}: ${step.name}`),
    );
    expect(unguarded).toEqual([]);
  });

  it('checks the cask with the cask step before the Release is drafted', () => {
    const names = (release?.steps ?? []).map((step) => step.name);
    expect(names.indexOf('Cask')).toBeGreaterThanOrEqual(0);
    expect(names.indexOf('Cask')).toBeLessThan(names.indexOf('GitHub Release as a draft'));
    expect(release?.steps[names.indexOf('Cask')]?.text).toContain('cask.mjs ensure cask/carrier.rb');
  });
});

describe('release.yml, the two architectures', () => {
  const app = jobs['app'];
  const text = (name: string) => (app?.steps ?? []).find((step) => step.name === name)?.text ?? '';

  it('builds the app once for Apple Silicon and once for Intel, each named by its suffix', () => {
    expect(workflow).toMatch(/matrix:\n\s+include:\n\s+- arch: arm64\n\s+suffix: ""\n\s+- arch: x86_64\n\s+suffix: "-intel"/);
    expect(workflow).toContain("CARRIER_ARCH: ${{ matrix.arch == 'x86_64' && 'x86_64' || '' }}");
    expect(workflow).toContain('name: app-${{ matrix.arch }}');
  });

  it('checks that the disk image holds the architecture it is named for, before it is signed', () => {
    const names = (app?.steps ?? []).map((step) => step.name);
    expect(text('Check the disk image')).toContain('lipo -archs check/Carrier.app/Contents/MacOS/Carrier');
    expect(names.indexOf('Check the disk image')).toBeLessThan(names.indexOf('Sign the disk image'));
  });

  it('checks the app inside the disk image: its signature, the engine as one executable of its architecture, and no Node and no claude-agent-sdk platform package', () => {
    const check = text('Check the disk image');
    expect(check).toContain('codesign --verify --deep --strict mount/Carrier.app');
    expect(check).toContain('Contents/Resources/engine');
    expect(check).toContain("find mount/Carrier.app -name 'claude-agent-sdk-*'");
    expect(check).toContain('-type f -name node');
    expect(check).toContain('for f in carrier sqlite.node sherpa-onnx.node libsherpa-onnx-c-api.dylib libonnxruntime.dylib; do');
    expect(check).toContain('lipo -archs "$ENGINE/$f")" = "$ARCH"');
  });

  it('runs the engine the person gets, signed with the Developer ID and the hardened runtime, before the image is signed for Sparkle', () => {
    const check = text('Check the disk image');
    expect(check).toMatch(/if \[ "\$SIGNING_MODE" = developer-id \]; then\n[^]*scripts\/check-engine-aot\.sh --exe "\$PWD\/\$ENGINE\/carrier"/);
    expect(check).toContain('test "$(readlink mount/Applications)" = /Applications');
  });

  it('signs the app with sign-app.sh in a step of its own, before the disk image', () => {
    const names = (app?.steps ?? []).map((step) => step.name);
    expect(text('Sign the app')).toContain('./macos/sign-app.sh macos/Carrier.app');
    expect(text('Sign the app'), 'no inline codesign: the order of signing lives in one script').not.toMatch(/^\s*codesign /m);
    expect(names.indexOf('Import the signing certificate')).toBeLessThan(names.indexOf('Sign the app'));
    expect(names.indexOf('Sign the app')).toBeLessThan(names.indexOf('Disk image'));
  });

  it('imports the certificate into a keychain made for the job, with a random password, and deletes it even when the job fails', () => {
    const names = (app?.steps ?? []).map((step) => step.name);
    const imported = text('Import the signing certificate');
    for (const secret of ['MACOS_CERTIFICATE_P12', 'MACOS_CERTIFICATE_PASSWORD', 'NOTARY_API_KEY_P8', 'NOTARY_API_KEY_ID', 'NOTARY_API_ISSUER_ID']) {
      expect(imported).toContain(`\${{ secrets.${secret} }}`);
    }
    expect(imported).toContain('openssl rand');
    expect(imported).toContain('security create-keychain');
    expect(imported).toContain('::add-mask::');
    expect(imported).toContain('set +x');
    expect(workflow.replace(/^ *#.*$/gm, ''), 'nothing turns tracing on').not.toMatch(/set -[a-z]*x|bash -x/);
    const cleanup = (app?.steps ?? []).find((step) => step.name === 'Delete the signing keychain');
    expect(cleanup?.text).toContain('if: always()');
    expect(cleanup?.text).toContain('security delete-keychain');
    expect(names.indexOf('Delete the signing keychain')).toBeGreaterThan(names.indexOf('Check the appcast'));
  });

  it('signs, tries and notarizes the desktop app in this order, and deletes the keychain', () => {
    const steps = (jobs['desktop']?.steps ?? []).map((step) => step.name || step.text.trim().split('\n')[0]);
    const order = ['*version', 'Compile the engine', '*certificate', 'Desktop app', 'Try the desktop app', '*notarize', '*checksum', "Check the desktop app's disk image", '*keychain'];
    expect(steps.filter((step) => order.includes(step!))).toEqual(order);
    expect(workflow).toMatch(/^ {6}IMAGE: Carrier-Desktop$/m);
  });

  it('keeps signing ad hoc, loudly, when there is no certificate secret, so a fork and a dry run still work', () => {
    const imported = text('Import the signing certificate');
    expect(imported).toContain('if [ -z "$MACOS_CERTIFICATE_P12" ]');
    expect(imported).toContain('::warning title=Signing ad hoc::');
    expect(imported).toContain('AD HOC, NOT NOTARIZED');
    expect(imported, 'the certificate without the notary secrets is a mistake, not a fallback').toContain('the Apple secrets are all or none');
    expect(text('Notarize and staple')).toContain('::warning title=Not notarized::');
  });

  it('notarizes the disk image with the API key, staples it, and only then makes the checksum and the Sparkle signature', () => {
    const names = (app?.steps ?? []).map((step) => step.name);
    const notarize = text('Notarize and staple');
    expect(workflow).toMatch(/^ {6}IMAGE: Carrier$/m);
    expect(notarize).toContain('./macos/notarize.sh "out/$IMAGE-$VERSION$SUFFIX.dmg"');
    expect(notarize).toContain('CARRIER_NOTARY_KEY_PATH');
    expect(notarize).toContain('trap \'rm -f "$KEY_PATH"\' EXIT');
    expect(notarize).not.toMatch(/--password|--apple-id/);
    expect(names.indexOf('Disk image')).toBeLessThan(names.indexOf('Notarize and staple'));
    // stapling changes the file, so what is computed over it comes after
    expect(names.indexOf('Notarize and staple')).toBeLessThan(names.indexOf('Checksum'));
    expect(names.indexOf('Notarize and staple')).toBeLessThan(names.indexOf('Check the disk image'));
    expect(names.indexOf('Notarize and staple')).toBeLessThan(names.indexOf('Sign the disk image'));
    expect(text('Disk image'), 'the checksum is not made before the stapling').not.toContain('shasum');
    expect(text('Checksum')).toContain('shasum -a 256 "$IMAGE-$VERSION$SUFFIX.dmg"');
    // the Sparkle signature is over the file as it is published, so it is made on the stapled disk image and last
    expect(names.indexOf('Checksum')).toBeLessThan(names.indexOf('Sign the disk image'));
    expect(text('Sign the disk image')).toContain('"out/Carrier-$VERSION$SUFFIX.dmg"');
    expect(names.indexOf('Sign the disk image')).toBeLessThan(names.indexOf('Appcast'));
  });

  it('checks what Gatekeeper says of a notarized image and that the app has the hardened runtime and no exception', () => {
    const check = text('Check the disk image');
    expect(check).toContain('xcrun stapler validate');
    expect(check).toContain('spctl -a -t open --context context:primary-signature -vv');
    expect(check).toContain('spctl -a -vv mount/Carrier.app');
    expect(check).toContain('(runtime)');
    expect(check).toContain('com.apple.security.cs.');
  });

  it('builds a server tarball on a runner of each platform and architecture (AOT does not cross-compile), packs it and checks it', () => {
    const server = jobs['server'];
    const steps = server?.steps ?? [];
    for (const leg of ['{ target: darwin-arm64, os: macos-26 }', '{ target: darwin-x64, os: macos-26 }', '{ target: linux-x64, os: ubuntu-latest }', '{ target: linux-arm64, os: ubuntu-24.04-arm }']) {
      expect(workflow).toContain(`- ${leg}`);
    }
    const compile = steps.find((step) => step.name === 'Compile the engine')?.text ?? '';
    expect(compile, 'the Intel Mac executable is made by an x64 Bun under Rosetta').toMatch(/if \[ "\$TARGET" = darwin-x64 \]; then\n\s+pnpm install --frozen-lockfile --cpu arm64 --cpu x64\n\s+export CARRIER_BUN="arch -x86_64 bun"\n/);
    expect(compile).toContain('scripts/build-engine-aot.sh --out "$RUNNER_TEMP/engine"');
    const pack = steps.find((step) => step.name === 'Pack')?.text ?? '';
    expect(pack).toContain('scripts/pack-server.sh --platform "${TARGET%-*}" --arch "${TARGET#*-}" --engine "$RUNNER_TEMP/engine" --out "out/carrier-server-$VERSION-$TARGET.tar.gz"');
    expect(steps.find((step) => step.name === 'Check the tarball')?.text).toContain('scripts/check-engine-aot.sh --exe "$PWD/$ROOT/bin/carrier"');
    expect(steps.map((step) => step.name)).toEqual(expect.arrayContaining(['Bun', 'Bun for Intel', 'Rosetta']));
    expect(server?.needs).toEqual(['pack']);
  });

  it('puts both disk images, their checksums, both dSYMs, the four server tarballs with their checksums and both appcasts on the Release, and both shas in the cask', () => {
    const steps = release?.steps ?? [];
    const draft = steps.find((step) => step.name === 'GitHub Release as a draft')?.text ?? '';
    const server = ['darwin-arm64', 'darwin-x64', 'linux-arm64', 'linux-x64'].flatMap((target) => [`carrier-server-$VERSION-${target}.tar.gz`, `carrier-server-$VERSION-${target}.tar.gz.sha256`]);
    for (const file of ['Carrier-$VERSION.dmg', 'Carrier-$VERSION-intel.dmg', 'Carrier-$VERSION.dmg.sha256', 'Carrier-$VERSION-intel.dmg.sha256', 'Carrier-$VERSION.dSYM.zip', 'Carrier-$VERSION-intel.dSYM.zip', ...server]) {
      expect(draft).toContain(`"out/${file}"`);
    }
    expect(draft, 'the app is a disk image and no zip').not.toMatch(/Carrier-\$VERSION(-intel)?\.zip/);
    expect(steps.find((step) => step.name === 'Attach the appcasts')?.text).toContain('out/appcast.xml out/appcast-intel.xml');
    expect(steps.find((step) => step.name === 'Cask')?.text).toContain('cask.mjs release cask/carrier.rb "$VERSION" "$ARM_SHA256" "$INTEL_SHA256"');
  });
});

// appcast.mjs reads an app with macOS's plutil and lipo, so its test runs where they are, with Node's own binary as the app's one-architecture executable.
const lipoArchs = (() => {
  try {
    return execFileSync('lipo', ['-archs', process.execPath], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
  } catch {
    return '';
  }
})();

describe.skipIf(lipoArchs !== 'arm64' && lipoArchs !== 'x86_64')('appcast.mjs', () => {
  const suffix = lipoArchs === 'arm64' ? '' : '-intel';
  const { privateKey } = generateKeyPairSync('ed25519');
  const seed = Buffer.from(privateKey.export({ format: 'der', type: 'pkcs8' })).subarray(-32);
  const publicKey = createPublicKey(createPrivateKey({ key: privateKey.export({ format: 'pem', type: 'pkcs8' }) })).export({ format: 'der', type: 'spki' }).subarray(-32).toString('base64');

  // a Carrier.app with the plist keys the script reads, and a disk image (any bytes) signed with the key
  function fixture() {
    const dir = mkdtempSync(join(tmpdir(), 'appcast-'));
    onTestFinished(() => rmSync(dir, { recursive: true, force: true }));
    const app = join(dir, 'Carrier.app');
    mkdirSync(join(app, 'Contents/MacOS'), { recursive: true });
    copyFileSync(process.execPath, join(app, 'Contents/MacOS/Carrier'));
    const plist = { CFBundleShortVersionString: '1.2.3', CFBundleVersion: '45', LSMinimumSystemVersion: '26.0', SUPublicEDKey: publicKey };
    writeFileSync(
      join(app, 'Contents/Info.plist'),
      `<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>${Object.entries(plist).map(([key, value]) => `<key>${key}</key><string>${value}</string>`).join('')}</dict></plist>\n`,
    );
    const dmg = join(dir, `Carrier-1.2.3${suffix}.dmg`);
    writeFileSync(dmg, 'not really a disk image');
    const signature = sign(null, readFileSync(dmg), privateKey).toString('base64');
    return { dir, app, dmg, signature, appcast: join(dir, 'appcast.xml') };
  }
  const run = (args: string[]) => execFileSync(process.execPath, [join(scripts, 'appcast.mjs'), ...args], { env: { ...process.env, SPARKLE_PRIVATE_KEY: seed.toString('base64') }, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });

  it('writes the enclosure as the disk image of the app\'s architecture', () => {
    const { app, dmg, signature, appcast } = fixture();
    run(['write', app, dmg, signature, appcast]);
    const xml = readFileSync(appcast, 'utf8');
    expect(xml).toContain(`url="https://github.com/AshuLab/carrier/releases/download/v1.2.3/Carrier-1.2.3${suffix}.dmg"`);
    expect(xml).toContain(`length="${readFileSync(dmg).length}"`);
    expect(xml).not.toContain('.zip');
  });

  it('checks an appcast it wrote against the app, the disk image and the key, and refuses another disk image', () => {
    const { app, dmg, signature, appcast, dir } = fixture();
    run(['write', app, dmg, signature, appcast]);
    expect(run(['check', appcast, app, dmg])).toContain('appcast ok: 1.2.3');
    const other = join(dir, 'other.dmg');
    writeFileSync(other, 'a different disk image');
    expect(() => run(['check', appcast, app, other])).toThrow(/length|signature/);
  });
});

describe('macos-bundle.yml, the pull request check of the bundle', () => {
  const bundle = readFileSync(join(import.meta.dirname, '../../.github/workflows/macos-bundle.yml'), 'utf8');

  it('checks the bundle of both architectures, so a change that breaks the Intel one fails before a release', () => {
    expect(bundle).toContain('name: Bundle (arm64)');
    expect(bundle).toContain('name: Bundle (x86_64)');
    expect(bundle).toContain('CARRIER_ARCH: x86_64');
  });

  it('builds the disk image once, so a change to make-dmg.sh fails before a release', () => {
    expect(bundle).toContain('./macos/make-dmg.sh macos/Carrier.app');
    expect(bundle).toContain("'macos/make-dmg.sh'");
  });
});

describe('github-release.sh', () => {
  // A gh that records its calls; `release view` answers from FAKE_RELEASE_EXISTS.
  function run(args: string[], exists: boolean) {
    const dir = mkdtempSync(join(tmpdir(), 'gh-'));
    onTestFinished(() => rmSync(dir, { recursive: true, force: true }));
    const log = join(dir, 'calls.log');
    writeFileSync(join(dir, 'gh'), `#!/bin/sh\necho "$*" >> "$FAKE_LOG"\n[ "$1 $2" != "release view" ] || [ "$FAKE_RELEASE_EXISTS" = yes ]\n`);
    chmodSync(join(dir, 'gh'), 0o755);
    execFileSync(join(scripts, 'github-release.sh'), args, {
      env: { PATH: `${dir}:${process.env.PATH}`, GITHUB_REPOSITORY: 'o/r', FAKE_LOG: log, FAKE_RELEASE_EXISTS: exists ? 'yes' : 'no' },
    });
    return readFileSync(log, 'utf8').trim().split('\n');
  }

  it('creates the release as a draft, without making the tag', () => {
    const calls = run(['draft', '1.2.3', 'a.zip', 'a.zip.sha256'], false);
    expect(calls.at(-1)).toBe('release create v1.2.3 a.zip a.zip.sha256 --draft --verify-tag --title v1.2.3 --generate-notes --repo o/r');
    expect(calls.join('\n')).not.toContain('--draft=false');
  });

  it('replaces the files of a release that is already there and leaves its state alone', () => {
    const calls = run(['draft', '1.2.3', 'a.zip'], true);
    expect(calls.at(-1)).toBe('release upload v1.2.3 a.zip --clobber --repo o/r');
    expect(calls.join('\n')).not.toMatch(/release (create|edit)/);
  });

  it('attaches the appcast over an old one and publishes last', () => {
    expect(run(['attach', '1.2.3', 'appcast.xml'], true)).toEqual(['release upload v1.2.3 appcast.xml --clobber --repo o/r']);
    expect(run(['publish', '1.2.3'], true)).toEqual(['release edit v1.2.3 --draft=false --repo o/r']);
  });
});

describe('cask.mjs', () => {
  function ensure(text: string) {
    const dir = mkdtempSync(join(tmpdir(), 'cask-'));
    onTestFinished(() => rmSync(dir, { recursive: true, force: true }));
    const file = join(dir, 'carrier.rb');
    writeFileSync(file, text);
    execFileSync(join(scripts, 'cask.mjs'), ['ensure', file]);
    return readFileSync(file, 'utf8');
  }
  const once = (text: string, part: string) => text.split(part).length - 1;
  const old = `cask "carrier" do
  version "1.0.0"
  homepage "https://example.com"

  depends_on macos: :tahoe

  app "Carrier.app"

  postflight_steps do
    run "/usr/bin/xattr"
  end

  zap trash: "~/Library/Preferences/dev.ashulab.carrier.plist"
end
`;

  it('adds auto_updates and the cache to a cask that has neither, keeping the rest', () => {
    const out = ensure(old);
    expect(out).toContain('  auto_updates true\n  depends_on macos: :tahoe');
    expect(out).toContain('postflight_steps do\n    run "/usr/bin/xattr"\n  end');
    expect(out).toContain('  zap trash: [\n    "~/Library/Caches/dev.ashulab.carrier",\n    "~/Library/Preferences/dev.ashulab.carrier.plist",\n  ]\nend\n');
  });

  it('adds a zap to a cask that has none', () => {
    const out = ensure(old.replace(/ {2}zap trash.*\n/, ''));
    expect(out).toContain('  zap trash: [\n    "~/Library/Caches/dev.ashulab.carrier",\n  ]\nend\n');
  });

  it('declares each once however often it runs and changes nothing already right', () => {
    const first = ensure(old);
    const second = ensure(first);
    expect(second).toBe(first);
    expect(once(second, 'auto_updates')).toBe(1);
    expect(once(second, 'Library/Caches/dev.ashulab.carrier')).toBe(1);
    expect(ensure(readFileSync(seed, 'utf8'))).toBe(readFileSync(seed, 'utf8'));
  });

  it('turns auto_updates false into true', () => {
    expect(ensure(old.replace('  depends_on', '  auto_updates false\n  depends_on'))).toContain('  auto_updates true\n');
  });

  describe('release', () => {
    const arm = 'a'.repeat(64);
    const intel = 'b'.repeat(64);
    function release(text: string, version = '1.2.3', shas = [arm, intel]) {
      const dir = mkdtempSync(join(tmpdir(), 'cask-'));
      onTestFinished(() => rmSync(dir, { recursive: true, force: true }));
      const file = join(dir, 'carrier.rb');
      writeFileSync(file, text);
      execFileSync(join(scripts, 'cask.mjs'), ['release', file, version, ...shas]);
      return readFileSync(file, 'utf8');
    }
    const flat = `cask "carrier" do
  version "1.0.0"
  sha256 "${'0'.repeat(64)}"

  url "https://github.com/AshuLab/carrier/releases/download/v#{version}/Carrier-#{version}.dmg"
  name "Carrier"

  depends_on formula: "carrier"
  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Carrier.app"
end
`;

    it('gives each architecture its own disk image and checksum', () => {
      const out = release(flat);
      expect(out).toContain('  version "1.2.3"\n\n  on_arm do\n    sha256 "' + arm + '"\n    url "https://github.com/AshuLab/carrier/releases/download/v#{version}/Carrier-#{version}.dmg"\n  end\n');
      expect(out).toContain('  on_intel do\n    sha256 "' + intel + '"\n    url "https://github.com/AshuLab/carrier/releases/download/v#{version}/Carrier-#{version}-intel.dmg"\n  end\n\n  name "Carrier"');
    });

    it('drops the Apple Silicon only requirement and keeps the rest', () => {
      const out = release(flat);
      expect(out).not.toContain('depends_on arch');
      expect(out).toContain('  depends_on formula: "carrier"\n  depends_on macos: :tahoe\n\n  app "Carrier.app"\nend\n');
      expect(out, 'the flat sha256 and url are gone').not.toMatch(/^ {2}(sha256|url)\b/m);
    });

    it('rewrites the version and the checksums of a cask it already shaped, and nothing else', () => {
      const first = release(flat);
      expect(release(first)).toBe(first);
      const next = release(first, '1.2.4', ['c'.repeat(64), intel]);
      expect(next).toBe(first.replace('1.2.3', '1.2.4').replace(arm, 'c'.repeat(64)));
    });

    it('turns the seed into a cask that audits as it is written, and ensure leaves it alone', () => {
      const seeded = release(readFileSync(seed, 'utf8'));
      expect(once(seeded, 'on_arm do')).toBe(1);
      expect(once(seeded, 'on_intel do')).toBe(1);
      expect(ensure(seeded)).toBe(seeded);
    });

    it('refuses a version or a checksum that is not one', () => {
      expect(() => release(flat, '1.2', [arm, intel])).toThrow();
      expect(() => release(flat, '1.2.3', [arm, 'nope'])).toThrow();
    });
  });

  it('keeps the quarantine postflight of the seed', () => {
    expect(readFileSync(seed, 'utf8')).toContain('run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/Carrier.app"]');
  });
});
