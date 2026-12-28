import { useEffect } from 'react';
import { RefreshCwIcon } from '@/components/icons';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { ShareBar, ShareDot } from '@/components/ShareBar';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { FinishedWork } from './FinishedWork.tsx';
import { diskWords, sizeWords } from './project-words.ts';
import { holdsWords } from './ref-words.ts';
import { categories, useProjectRefs, type Category, type RefsProps } from './useProjectRefs.tsx';

const locale = navigator.language;
/** The color of each part of the disk, in the bar and beside its size. */
const colors = { main: 'var(--primary)', sessions: 'var(--color-teal-500)', epics: 'var(--color-orange-500)', other: 'var(--color-pink-500)' };

/** Reads them all again, from GitHub too. */
export const CheckAgain = ({ refs, loading }: Pick<RefsProps, 'refs'> & { loading: boolean }) => <Button size="sm" variant="ghost" disabled={loading} onClick={() => void refs.checkAgain()}>{loading ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>;

/** What the project takes on the disk, by what it is; each kind of worktree opens its list. */
export function ProjectDisk({ open, ...props }: RefsProps & { open(category: Category): void }) {
  const { store, project: { path }, refs } = props;
  const all = useProjectRefs(props);
  const { list, finished, checked, loading, removing, problem, bytes, measuredAt, isMeasuring, sizes, chosen, row } = all;
  useEffect(() => {
    void refs.show(undefined);
    void store.measure([path]).catch(() => {}); // the figure is one more thing to know
  }, [refs, store, path]);
  return (
    <>
      <RowGroup title={copy.projectsWorktreesTitle(locale)} action={<CheckAgain {...{ refs, loading }} />}>
        <Row title={copy.projectsTotal(locale)} detail={diskWords(measuredAt, isMeasuring, chosen)}>{bytes != null && <span className="text-sm font-semibold tabular-nums">{sizeWords(bytes)}</span>}</Row>
        {sizes && Object.values(sizes).some((size) => size > 0) && <div className="px-4 py-3"><ShareBar shares={(['main', ...categories] as const).map((key) => ({ key, value: sizes[key], color: colors[key] }))} /></div>}
        {list && row(list.main, { dot: colors.main })}
        {list && categories.map((which) => {
          const { worktrees, branches } = list.counts[which];
          const size = sizes?.[which] ?? 0;
          const safe = finished.filter(({ category }) => category === which).length;
          const unsaved = Object.values(checked).filter(({ category, verdict }) => category === which && verdict === 'unsaved').length;
          const going = list.refs.filter(({ id, category }) => category === which && removing.includes(id)).length;
          const words = [holdsWords(worktrees.length, branches), safe > 0 && copy.projectsRefsSafeCount(locale, { count: safe }), unsaved > 0 && copy.projectsRefsUnsavedCount(locale, { count: unsaved }), going > 0 && copy.projectsRefsRemovingCount(locale, { count: going })];
          return <LinkRow key={which} title={copy.projectsRefsScope(locale, { which })} detail={words.filter(Boolean).join(' · ')} value={<span className="flex items-center gap-1.5 tabular-nums"><ShareDot color={colors[which]} />{size > 0 ? sizeWords(size) : '—'}</span>} open={() => open(which)} />;
        })}
        {problem && <p role="alert" className="px-4 py-3 text-sm text-destructive">{problem.message}</p>}
      </RowGroup>
      <FinishedWork {...all} />
    </>
  );
}
