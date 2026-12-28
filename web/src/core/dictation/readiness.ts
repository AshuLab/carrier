import type { ModelStatus } from '../../../../src/client/connection/protocol.ts';
import type { PermissionRow } from '../onboarding/onboarding.ts';

type Mark = 'good' | 'attention' | 'quiet';
type Item = { of: 'microphone' | 'accessibility'; is: 'allowed' | 'denied' | 'notAsked'; mark: Mark } | { of: 'model'; is: 'ready' | 'missing' | 'downloading'; mark: Mark };

/** What dictating rests on, as the Mac app's `dictationReadiness`: a permission this place does not tell of is left out. */
export function readiness({ permissions = [], isGlobal, model }: { permissions?: PermissionRow[]; isGlobal: boolean; model?: Pick<ModelStatus, 'state'> }) {
  const items = permissions.flatMap(({ name, is }): Item[] => {
    if ((name !== 'microphone' && name !== 'accessibility') || is === 'unknown') return [];
    const isInTheWay = name === 'microphone' ? is === 'denied' : isGlobal; // the system only says of Accessibility whether it is allowed
    return [{ of: name, is, mark: is === 'allowed' ? 'good' : isInTheWay ? 'attention' : 'quiet' }];
  });
  if (model) {
    const { is } = model.state;
    items.push(is === 'ready' ? { of: 'model', is, mark: 'good' } : is === 'downloading' ? { of: 'model', is, mark: 'quiet' } : { of: 'model', is: 'missing', mark: 'attention' });
  }
  return { items, attention: items.filter(({ mark }) => mark === 'attention').length, isBlocked: items.some(({ of, mark }) => of === 'microphone' && mark === 'attention') };
}
