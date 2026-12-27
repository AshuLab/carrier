import { CheckIcon, CircleXIcon } from '@/components/icons';
import { Dot } from '@/components/Dot';
import { Spinner } from '@/components/ui/spinner';
import type { EpicRow } from '../../core/fleet/epics/rows.ts';
import { stateWords } from './epic-words.ts';

/** Where an epic is, as a mark. */
export function EpicMark({ row }: { row: EpicRow }) {
  const label = stateWords[row.state];
  if (row.state === 'running') return <Spinner aria-label={label} />;
  if (row.state === 'done') return <CheckIcon role="img" aria-label={label} className="text-muted-foreground" />;
  if (row.state === 'cancelled') return <CircleXIcon role="img" aria-label={label} className="text-muted-foreground" />;
  if (row.state === 'needsYou') return <Dot tone={row.attention === 'error' ? 'bad' : 'attention'} label={label} />;
  return <Dot tone={row.state === 'ready' ? 'good' : 'quiet'} label={label} />;
}
