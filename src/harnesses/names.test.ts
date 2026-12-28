import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { accountHarnessNames } from './names.ts';

test('the app has a row for every harness an account can run', () => {
  const page = readFileSync(new URL('../../apple/Sources/CarrierCore/Settings/Providers/ProvidersPage.swift', import.meta.url), 'utf8');
  for (const harness of accountHarnessNames) expect(page, harness).toContain(`("${harness}", "`);
});
