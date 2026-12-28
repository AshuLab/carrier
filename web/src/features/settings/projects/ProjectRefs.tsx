import { RefreshCwIcon, Trash2Icon, XIcon } from '@/components/icons';
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { OTHER, useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { SearchField } from '@/components/SearchField';
import { ShareBar, ShareDot } from '@/components/ShareBar';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import type { ListedProject } from '../../../connection/protocol.ts';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../core/preferences/preferences.ts';
import { timeAgoWords } from '../../../core/preferences/time.ts';
import { canPick, cleanupOf, projectRefsStore, type ProjectRef } from '../../../core/projects/project-refs.ts';
import type { Projects } from '../../../core/projects/projects.ts';
import { refQuestion, refsQuestion, type RefQuestion } from '../../../core/projects/ref-questions.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { usePreferences } from '../preference-rows.tsx';
import { diskWords, sizeWords } from './project-words.ts';
import { finishedWords, holdsWords, reportWords } from './ref-words.ts';
import { RefRow } from './RefRow.tsx';

const locale = navigator.language;
const categories = ['sessions', 'epics', 'other'] as const;
const about = { sessions: copy.projectsRefsSessionsAbout(locale), epics: copy.projectsRefsEpicsAbout(locale), other: copy.projectsRefsOtherAbout(locale) };
/** The color of each part of the disk, in the bar and beside its size. */
const colors = { main: 'var(--primary)', sessions: 'var(--color-teal-500)', epics: 'var(--color-orange-500)', other: 'var(--color-pink-500)' };
type Scope = '' | (typeof categories)[number];
type Props = { host: Host; store: Projects; project: ListedProject; preferences: PreferencesStore; /** Shows a folder, when it is on this machine. */ show?(path: string): void };

/** What the project takes on the disk, and its worktrees and branches: which can go, and taking them away. */
export function ProjectRefs({ host: { connection, catalog }, store, project: { path }, preferences, show }: Props) {
  const refs = useMemo(() => projectRefsStore(connection, path), [connection, path]);
  const { list, scope, checked, finished, loading, removing, picked, bulk, failed, problem } = useSyncExternalStore(refs.subscribe, refs.state);
  const { disk, measuring } = useSyncExternalStore(store.subscribe, store.state);
  const { info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const chosen = usePreferences(preferences);
  const ask = useAsk();
  const [typed, setTyped] = useState('');
  const [isChecking, setChecking] = useState(false);
  useEffect(() => {
    void refs.load();
    void store.measure([path]).catch(() => {}); // the figure is one more thing to know
  }, [refs, store, path]);
  const folder = expand(path, info?.home ?? '');
  const { bytes, measuredAt, parts = {} } = disk[folder] ?? {};
  const sizeOf = (at: string | null) => (at === null ? 0 : (parts[at] ?? 0));
  const sizeOfAll = (some: ProjectRef[]) => some.reduce((sum, ref) => sum + (ref.where === 'worktree' ? sizeOf(ref.path) : 0), 0);
  const sizes = list && { main: sizeOf(list.main.path), ...Object.fromEntries(categories.map((which) => [which, list.counts[which].worktrees.reduce((sum, at) => sum + sizeOf(at), 0)])) as Record<(typeof categories)[number], number> };
  const main = list?.defaultBranch ?? 'main';
  const remove = async (question: RefQuestion | undefined) => {
    if (question === undefined) return;
    const { title, message, answers: [first, other] } = question;
    const said = await ask({ title, detail: message, action: first.title, other: other?.title, destructive: true });
    if (said === undefined) return;
    await refs.remove((said === OTHER && other ? other : first).removals, sizeOf);
    void store.measure([path], 'now').catch(() => {});
  };
  const removeOne = async ({ id }: ProjectRef) => {
    const [found] = await refs.check([id]).catch(() => []);
    if (found) await remove(refQuestion(found, main, locale));
  };
  const removePicked = async () => {
    setChecking(true);
    const found = await refs.check(picked).catch(() => []);
    setChecking(false);
    await remove(refsQuestion(found, sizeWords(sizeOfAll(found)), main, locale));
  };
  const cleanUp = () => remove({ title: copy.projectsRefsCleanQuestion(locale, { count: finished.length }), message: copy.projectsRefsCleanSays(locale, { branch: main }), answers: [{ title: copy.projectsCleanUp(locale), removals: cleanupOf(finished) }] });
  const shown = list?.refs ?? [];
  const pickable = scope ? (list?.pickable ?? []) : shown.filter(canPick).map(({ id }) => id);
  const hidden = picked.filter((id) => shown.every((ref) => ref.id !== id)).length;
  const row = (ref: ProjectRef, isList: boolean) => (
    <RefRow
      key={ref.id} listed={ref} checked={checked[ref.id]} problem={failed[ref.id]?.message} isRemoving={removing.includes(ref.id)} remove={() => void removeOne(ref)} show={show}
      age={ref.where === 'main' || ref.at <= 0 ? undefined : timeAgoWords(ref.at, Date.now(), chosen, locale)} bytes={ref.path === null ? undefined : parts[ref.path]}
      dot={isList ? undefined : colors.main}
      {...(isList && { isPicked: picked.includes(ref.id), pick: (on: boolean) => refs.pick([ref.id], on) })}
    />
  );
  const isRunning = bulk !== undefined && bulk.done + bulk.failed < bulk.total;
  return (
    <div className="flex flex-col gap-6">
      <RowGroup title={copy.projectsWorktreesTitle(locale)} action={<Button size="sm" variant="ghost" disabled={loading} onClick={() => void refs.checkAgain()}>{loading ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>}>
        <Row title={copy.projectsTotal(locale)} detail={diskWords(measuredAt, measuring.includes(folder), chosen)}>{bytes != null && <span className="text-sm font-semibold tabular-nums">{sizeWords(bytes)}</span>}</Row>
        {sizes && Object.values(sizes).some((size) => size > 0) && <div className="px-4 py-3"><ShareBar shares={(['main', ...categories] as const).map((key) => ({ key, value: sizes[key], color: colors[key] }))} /></div>}
        {list && row(list.main, false)}
        {list && categories.map((which) => {
          const { worktrees, branches } = list.counts[which];
          const size = sizes?.[which] ?? 0;
          const safe = finished.filter(({ category }) => category === which).length;
          return <LinkRow key={which} title={copy.projectsRefsScope(locale, { which })} detail={[about[which], holdsWords(worktrees.length, branches), safe > 0 && copy.projectsRefsSafeCount(locale, { count: safe })].filter(Boolean).join(' · ')} value={<span className="flex items-center gap-1.5 tabular-nums"><ShareDot color={colors[which]} />{size > 0 ? sizeWords(size) : '—'}</span>} open={() => void refs.show(which, typed.trim())} />;
        })}
        {problem && <p role="alert" className="px-4 py-3 text-sm text-destructive">{problem.message}</p>}
      </RowGroup>
      {(finished.length > 0 || bulk) && (
        <RowGroup title={copy.projectsRefsFinished(locale)}>
          {finished.length > 0 && <Row title={copy.projectsRefsFinishedTitle(locale, { branch: main })} detail={finishedWords(finished, sizeOfAll(finished))}><Button size="sm" variant="secondary" disabled={removing.length > 0} onClick={() => void cleanUp()}>{copy.projectsCleanUp(locale)}</Button></Row>}
          {bulk && <Row title={copy.projectsLastCleanUp(locale)} detail={<span role="status">{isRunning ? copy.projectsRefsRemovingOf(locale, { done: bulk.done + bulk.failed + 1, total: bulk.total }) : reportWords(bulk)}</span>} />}
        </RowGroup>
      )}
      <div className="flex flex-col gap-2">
        <div className="flex gap-2">
          <div className="flex-1"><SearchField label={copy.projectsRefsSearch(locale)} query={typed} setQuery={(next) => {
            setTyped(next);
            void refs.show(scope, next.trim());
          }} /></div>
          <ChoiceSelect<Scope> label={copy.projectsRefsScope(locale, { which: 'all' })} value={scope ?? ''} choices={([['', 'all'], ...categories.map((which) => [which, which] as const)] as const).map(([value, which]) => ({ value, words: copy.projectsRefsScope(locale, { which }) }))} choose={(next) => void refs.show(next || undefined, typed.trim())} />
        </div>
        {list && shown.length === 0 && <EmptyState title={typed ? copy.projectsNothingMatches(locale) : copy.projectsRefsEmpty(locale)} line={typed ? copy.projectsRefsNoMatch(locale) : copy.projectsRefsEmptyLine(locale)} />}
        {shown.length > 0 && (
          <RowGroup>
            {shown.map((ref) => row(ref, true))}
            {list && shown.length < list.total && <Row title={<span className="font-normal text-muted-foreground">{copy.projectsRefsShowing(locale, { shown: shown.length, total: list.total })}</span>}><Button variant="secondary" size="sm" disabled={loading} onClick={() => void refs.more()}>{copy.projectsRefsShowMore(locale, { count: Math.min(20, list.total - shown.length) })}</Button></Row>}
          </RowGroup>
        )}
        {picked.length > 0 && (
          <div role="toolbar" aria-label={copy.projectsRefsSelection(locale)} className="sticky bottom-3 z-10 flex flex-wrap items-center gap-2 self-center rounded-xl border bg-popover p-1.5 pl-3 text-sm shadow-md">
            <span role="status">{isChecking ? copy.projectsRefsCheckingPicked(locale) : [copy.projectsRefsSelected(locale, { count: picked.length }), hidden > 0 && copy.projectsRefsNotShown(locale, { count: hidden })].filter(Boolean).join(' · ')}</span>
            {pickable.some((id) => picked.includes(id) === false) && <Button size="sm" variant="ghost" onClick={() => refs.pick(pickable, true)}>{copy.projectsRefsSelectAll(locale, { count: pickable.length })}</Button>}
            <Button size="sm" variant="destructive" disabled={isChecking} onClick={() => void removePicked()}><Trash2Icon />{copy.projectsRefsRemoveSelected(locale)}</Button>
            <Button size="icon-sm" variant="ghost" aria-label={copy.projectsRefsClearSelection(locale)} onClick={() => refs.pick(picked, false)}><XIcon /></Button>
          </div>
        )}
      </div>
    </div>
  );
}
