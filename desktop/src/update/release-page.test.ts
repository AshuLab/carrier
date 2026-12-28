import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test, vi } from 'vitest';
import { imageOf, pageUpdates } from './release-page.ts';

const image = 'Carrier-Desktop-0.46.0.dmg';
const release = (tag: string, ...names: string[]) => ({ tag_name: tag, published_at: '2026-12-28T00:00:00Z', assets: names.map((name) => ({ name })) });
function open(answer: object, arch = 'arm64', version = '0.45.0') {
  const opened: string[] = [];
  const updates = pageUpdates({ version, arch, open: (address) => opened.push(address), changed: vi.fn(), log: vi.fn(), get: async () => Response.json(answer) });
  return { updates, opened };
}

test('a newer release with an image for this Mac is offered, and downloaded in the browser', async () => {
  const { updates, opened } = open(release('v0.46.0', image));
  await updates.download(); // nothing was found yet
  await updates.check();
  expect(updates.state()).toMatchObject({ is: 'available', version: '0.46.0', date: '2026-12-28T00:00:00Z', isByHand: true });
  await updates.download();
  expect(opened).toEqual([`https://github.com/AshuLab/carrier/releases/download/v0.46.0/${image}`]);
  expect(updates.state().is).toBe('available');
});

test('an older one, the same one, and one with no image for this Mac are not offered', async () => {
  for (const { updates } of [open(release('v0.9.0', 'Carrier-Desktop-0.9.0.dmg')), open(release('v0.45.0', 'Carrier-Desktop-0.45.0.dmg')), open(release('v0.46.0', image), 'x64'), open(release('v0.46.0', 'Carrier-0.46.0.dmg'))]) {
    await updates.check();
    expect(updates.state()).toMatchObject({ is: 'none' });
    expect(updates.state()).not.toHaveProperty('isUnchecked');
  }
});

test('an answer that is not a release opens nothing and is said', async () => {
  const { updates, opened } = open(release('v1/../../other', image));
  await updates.check();
  await updates.download();
  expect([updates.state(), opened]).toMatchObject([{ is: 'none', isUnchecked: true }, []]);
});

test('the names it looks for are the ones the release publishes', () => {
  const workflow = readFileSync(join(import.meta.dirname, '../../../.github/workflows/release.yml'), 'utf8');
  const attached = workflow.slice(workflow.indexOf('name: Attach the desktop app'));
  for (const arch of ['arm64', 'x64']) expect(attached).toContain(`"out/${imageOf('$VERSION', arch)}"`);
});
