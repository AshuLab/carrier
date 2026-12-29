import { GitBranchIcon, SearchIcon, Trash2Icon, XIcon } from '@/components/icons';
import { useEffect, useState } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { Row, RowGroup } from '@/components/Rows';
import { SearchField } from '@/components/SearchField';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { refsQuestion } from '../../../core/projects/ref-questions.ts';
import type { ProjectRef } from '../../../core/projects/project-refs.ts';
import { useScreenTitle } from '../screen-title.ts';
import { FinishedWork } from './FinishedWork.tsx';
import { CheckAgain } from './ProjectDisk.tsx';
import { projectName, sizeWords } from './project-words.ts';
import { holdsWords } from './ref-words.ts';
import { useProjectRefs, type Category, type RefsProps } from './useProjectRefs.tsx';

const locale = navigator.language;
const about = { sessions: copy.projectsRefsSessionsAbout(locale), epics: copy.projectsRefsEpicsAbout(locale), other: copy.projectsRefsOtherAbout(locale) };

/** The ones of an epic together; the others, worktrees and then branches. */
function groupsOf(refs: ProjectRef[], category: Category): [string, ProjectRef[]][] {
  const isTree = ({ where }: ProjectRef) => where === 'worktree';
  const groups: [string, ProjectRef[]][] = category === 'epics' ? [...Map.groupBy(refs, ({ feature }) => feature ?? '')]
    : [[copy.projectsRefsWorktrees(locale), refs.filter(isTree)], [copy.projectsRefsBranches(locale), refs.filter((ref) => !isTree(ref))]];
  return groups.filter(([, mine]) => mine.length > 0);
}

/** The worktrees and branches of one kind: which can go, and taking them away. */
export function ProjectRefs({ category, ...props }: RefsProps & { category: Category }) {
  const { refs, project } = props;
  const all = useProjectRefs(props);
  const { list, scope, loading, picked, problem, sizes, sizeOfAll, main, remove, row } = all;
  const [typed, setTyped] = useState('');
  const [isChecking, setChecking] = useState(false);
  useScreenTitle(copy.projectsRefsScope(locale, { which: category }), projectName(project));
  useEffect(() => void refs.show(category), [refs, category]);
  const search = (next: string) => {
    setTyped(next);
    void refs.show(category, next.trim());
  };
  const removePicked = async () => {
    setChecking(true);
    const found = await refs.check(picked).catch(() => []);
    setChecking(false);
    await remove(refsQuestion(found, sizeWords(sizeOfAll(found)), main, locale));
  };
  const shown = scope === category ? (list?.refs ?? []).filter((ref) => ref.category === category) : []; // until its own come, the list is of the whole project
  const pickable = list?.pickable ?? [];
  const hidden = picked.filter((id) => shown.every((ref) => ref.id !== id)).length;
  const groups = groupsOf(shown, category);
  const count = list?.counts[category];
  return (
    <>
      <SearchField label={copy.projectsRefsSearch(locale)} query={typed} setQuery={search} />
      <RowGroup title={copy.projectsRefsDisk(locale)} note={about[category]} action={<CheckAgain {...{ refs, loading }} />}>
        <Row title={copy.projectsTotal(locale)} detail={count && holdsWords(count.worktrees.length, count.branches)}><span className="text-sm font-semibold tabular-nums">{sizes?.[category] ? sizeWords(sizes[category]) : '—'}</span></Row>
        {problem && <p role="alert" className="px-4 py-3 text-sm text-destructive">{problem.message}</p>}
      </RowGroup>
      {shown.length === 0 && <RowGroup>{loading ? <EmptyState isLoading title={copy.chatLoading(locale)} /> : typed ? <EmptyState icon={<SearchIcon />} title={copy.projectsNothingMatches(locale)} line={copy.projectsRefsNoMatch(locale)}><Button size="sm" variant="secondary" onClick={() => search('')}>{copy.projectsClearSearch(locale)}</Button></EmptyState> : <EmptyState icon={<GitBranchIcon />} title={copy.projectsRefsEmpty(locale)} line={copy.projectsRefsEmptyLine(locale)} />}</RowGroup>}
      {groups.map(([title, mine], at) => (
        <RowGroup key={title} title={title}>
          {mine.map((ref) => row(ref, { isPickable: true }))}
          {list && at === groups.length - 1 && shown.length < list.total && <Row title={<span className="font-normal text-muted-foreground">{copy.projectsRefsShowing(locale, { shown: shown.length, total: list.total })}</span>}><Button variant="secondary" size="sm" disabled={loading} onClick={() => void refs.more()}>{copy.projectsRefsShowMore(locale, { count: Math.min(20, list.total - shown.length) })}</Button></Row>}
        </RowGroup>
      ))}
      {scope === category && typed === '' && <FinishedWork {...all} />}
      {picked.length > 0 && (
        <div role="toolbar" aria-label={copy.projectsRefsSelection(locale)} className="sticky bottom-3 z-10 flex flex-wrap items-center gap-2 self-center rounded-xl border bg-popover p-1.5 pl-3 text-sm shadow-md">
          <span role="status">{isChecking ? copy.projectsRefsCheckingPicked(locale) : [copy.projectsRefsSelected(locale, { count: picked.length }), hidden > 0 && copy.projectsRefsNotShown(locale, { count: hidden })].filter(Boolean).join(' · ')}</span>
          {pickable.some((id) => picked.includes(id) === false) && <Button size="sm" variant="ghost" onClick={() => refs.pick(pickable, true)}>{copy.projectsRefsSelectAll(locale, { count: pickable.length })}</Button>}
          <Button size="sm" variant="destructive" disabled={isChecking} onClick={() => void removePicked()}><Trash2Icon />{copy.projectsRefsRemoveSelected(locale)}</Button>
          <Button size="icon-sm" variant="ghost" aria-label={copy.projectsRefsClearSelection(locale)} onClick={() => refs.pick(picked, false)}><XIcon /></Button>
        </div>
      )}
    </>
  );
}
