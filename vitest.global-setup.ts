import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

/** The Carrier folder of a test that sets none, and of work that outlives a test which took its own back: never the person's `~/.carrier`. */
export default function setup() {
  const home = mkdtempSync(join(tmpdir(), 'carrier-test-home-'));
  process.env.CARRIER_HOME = home;
  return () => rmSync(home, { recursive: true, force: true });
}
