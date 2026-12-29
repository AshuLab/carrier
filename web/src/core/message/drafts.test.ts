import { expect, test } from 'vitest';
import type { Reference } from '../../../../src/client/connection/protocol.ts';
import { draftReference, referenceOf } from './drafts.ts';

test.each<Reference>([
  { kind: 'session', token: '@The login', sessionId: 'a1b2' },
  { kind: 'agent', token: '@claude', agent: 'claude' },
  { kind: 'host', token: '@Mac mini', serverId: '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d', name: 'Mac mini' },
])('a draft gives back the $kind it named, also one the app wrote', (reference) => {
  expect(referenceOf(draftReference(reference))).toEqual([reference]);
});
