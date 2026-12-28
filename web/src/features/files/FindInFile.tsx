import { ChevronDownIcon, ChevronUpIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { MOST_MATCHES } from '../../core/files/lines.ts';

const locale = navigator.language;
type Props = { name: string; words: string; setWords(words: string): void; /** The one that is shown, from 0, of how many. */ at: number; total: number; go(at: number): void };

/** Words that are looked for in a file, and the way through where they are. */
export function FindInFile({ name, words, setWords, at, total, go }: Props) {
  const step = (by: 1 | -1) => total > 0 && go((at + by + total) % total);
  const count = { current: at + 1, total };
  return (
    <>
      <Input className="h-7 min-w-24" aria-label={copy.explorerFindIn(locale, { name })} placeholder={copy.explorerFind(locale)} value={words} onChange={({ target }) => setWords(target.value)} onKeyDown={({ key, shiftKey }) => key === 'Enter' && step(shiftKey ? -1 : 1)} />
      {words && (
        <>
          <span role="status" className="shrink-0 text-xs text-muted-foreground tabular-nums">{total === 0 ? copy.explorerFindNone(locale) : total === MOST_MATCHES ? copy.explorerFindCountMore(locale, count) : copy.explorerFindCount(locale, count)}</span>
          <Button variant="ghost" size="icon-xs" disabled={total === 0} aria-label={copy.pieceFindPrevious(locale)} title={copy.pieceFindPrevious(locale)} onClick={() => step(-1)}><ChevronUpIcon /></Button>
          <Button variant="ghost" size="icon-xs" disabled={total === 0} aria-label={copy.pieceFindNext(locale)} title={copy.pieceFindNext(locale)} onClick={() => step(1)}><ChevronDownIcon /></Button>
        </>
      )}
    </>
  );
}
