import { PencilIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { useScratch } from './useScratch.ts';
import type { App } from './useSessionDeeds.ts';

const words = copy.sessionsNewScratch(navigator.language);

/** Begins a session of no project, where the host has them. */
export function NewScratch(app: Pick<App, 'hosts' | 'where'>) {
  const begin = useScratch(app);
  return begin && <Button variant="ghost" size="icon-xs" aria-label={words} title={words} onClick={begin}><PencilIcon /></Button>;
}
