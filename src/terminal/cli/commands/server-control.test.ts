import { expect, test } from 'vitest';
import { jobPath } from './server-control.ts';

test("a compiled Carrier's login job keeps the folder of the person's node, so agents installed with npm start", () => {
  expect(jobPath('/opt/carrier-server/bin/carrier', '/Users/a/.nvm/versions/node/v26.0.0/bin/node')).toBe(
    '/opt/carrier-server/bin:/Users/a/.nvm/versions/node/v26.0.0/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin',
  );
});

test('under Node the folder of that node appears once, and with no node only Carrier and the usual folders remain', () => {
  expect(jobPath('/Users/a/.nvm/bin/node', '/Users/a/.nvm/bin/node')).toBe('/Users/a/.nvm/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin');
  expect(jobPath('/opt/carrier-server/bin/carrier', undefined)).toBe('/opt/carrier-server/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin');
});
