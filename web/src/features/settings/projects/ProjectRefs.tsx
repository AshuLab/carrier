import { FolderIcon, GitBranchIcon, RefreshCwIcon } from '@/components/icons';
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Spinner } from '@/components/ui/spinner';
import type { ListedProject } from '../../../connection/protocol.ts';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { cleanupOf, losesWork, projectRefsStore, removalOf, type ProjectRef } from '../../../core/projects/project-refs.ts';
import type { Projects } from '../../../core/projects/projects.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { sizeWords, verdictWords } from './project-words.ts';

const locale = navigator.language;
type Scope = '' | 'sessions' | 'epics' | 'other';

/** What the project takes on the disk, and its worktrees and branches: which can go, and taking them away. */
export function ProjectRefs({ host: { connection, catalog }, store, project: { path } }: { host: Host; store: Projects; project: ListedProject }) {
  const refs = useMemo(() => projectRefsStore(connection, path), [connection, path]);
  const { list, scope, checked, finished, loading, removing, failed, problem } = useSyncExternalStore(refs.subscribe, refs.state);
  const { disk, measuring } = useSyncExternalStore(store.subscribe, store.state);
  const { info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const ask = useAsk();
  const [typed, setTyped] = useState('');
  useEffect(() => {
    void refs.load();
    void store.measure([path]).catch(() => {}); // the figure is one more thing to know
  }, [refs, store, path]);
  const folder = expand(path, info?.home ?? '');
  const bytes = disk[folder]?.bytes;
  const nameOf = ({ branch, path: at }: ProjectRef) => branch ?? at?.split('/').at(-1) ?? copy.projectsWorktreeDetached(locale);
  const remove = async (ref: ProjectRef) => {
    const [found] = await refs.check([ref.id]).catch(() => []);
    if (found === undefined) return;
    const name = nameOf(found);
    const lost = [found.dirty > 0 && copy.projectsDeleteUncommitted(locale, { name }), found.onlyHere > 0 && copy.projectsDeleteNotPushed(locale, { name }), found.open && copy.projectsDeleteWorktreeSessionOpen(locale, { branch: name })].filter(Boolean).join('\n');
    const said = await ask({ title: copy.projectsRemoveDialog(locale, { name }), detail: lost || undefined, action: copy.projectsRemove(locale), destructive: losesWork(found) || found.open });
    if (said !== undefined) await refs.remove([removalOf(found)]);
  };
  const names = new Intl.ListFormat(locale).format(finished.slice(0, 5).map(nameOf).concat(finished.length > 5 ? [`+${finished.length - 5}`] : []));
  const cleanUp = async () => {
    const said = await ask({ title: copy.projectsCleanUpQuestion(locale, { words: names }), action: copy.projectsCleanUp(locale), destructive: true });
    if (said !== undefined) await refs.remove(cleanupOf(finished));
  };
  return (
    <RowGroup title={copy.projectsWorktreesTitle(locale)} action={<Button size="sm" variant="ghost" disabled={loading} onClick={() => void refs.checkAgain()}>{loading ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>}>
      <Row title={copy.projectsTotal(locale)}><span className="text-sm text-muted-foreground tabular-nums">{measuring.includes(folder) ? copy.projectsDiskMeasuring(locale) : bytes == null ? copy.projectsDiskNotMeasured(locale) : sizeWords(bytes)}</span></Row>
      {finished.length > 0 && <Row title={copy.projectsCleanUpTitle(locale)} detail={copy.projectsCleanUpDetail(locale, { words: names })}><Button size="sm" variant="outline" disabled={removing.length > 0} onClick={() => void cleanUp()}>{copy.projectsCleanUp(locale)}</Button></Row>}
      {problem && <p role="alert" className="px-4 py-3 text-sm text-destructive">{problem.message}</p>}
      <div className="flex gap-2 p-3">
        <Input type="search" aria-label={copy.projectsRefsSearch(locale)} placeholder={copy.projectsRefsSearch(locale)} value={typed} onChange={({ target }) => {
          setTyped(target.value);
          void refs.show(scope, target.value.trim());
        }} />
        <ChoiceSelect<Scope> label={copy.projectsRefsScope(locale, { which: 'all' })} value={scope ?? ''} choices={([['', 'all'], ['sessions', 'sessions'], ['epics', 'epics'], ['other', 'other']] as const).map(([value, which]) => ({ value, words: copy.projectsRefsScope(locale, { which }) }))} choose={(next) => void refs.show(next || undefined, typed.trim())} />
      </div>
      {list?.refs.map((ref) => {
        const known = checked[ref.id];
        const verdict = known && verdictWords(known);
        const detail = [ref.session?.title, ref.path ?? (ref.where === 'origin' ? 'origin' : undefined)].filter(Boolean).join(' · ');
        return (
          <Row key={ref.id} icon={ref.where === 'worktree' ? <FolderIcon /> : <GitBranchIcon />} title={<span className="font-mono text-xs wrap-anywhere">{nameOf(ref)}</span>} detail={detail || undefined} problem={failed[ref.id]?.message}>
            {known?.pullRequest && <a className="text-xs underline underline-offset-3" href={known.pullRequest.url} target="_blank" rel="noreferrer noopener">#{known.pullRequest.number}</a>}
            {verdict && <Badge variant={known.verdict === 'safe' ? 'secondary' : 'outline'}>{verdict}</Badge>}
            {ref.isDefault || ref.locked || <Button size="sm" variant="ghost" aria-label={copy.projectsRemoveWorktreeLabel(locale, { branch: nameOf(ref) })} disabled={removing.includes(ref.id)} onClick={() => void remove(ref)}>{removing.includes(ref.id) ? <Spinner /> : copy.projectsRemove(locale)}</Button>}
          </Row>
        );
      })}
      {list && list.refs.length < list.total && <div className="p-2"><Button variant="ghost" size="sm" disabled={loading} onClick={() => void refs.more()}>{copy.chatSubagentResultShowMore(locale)}</Button></div>}
    </RowGroup>
  );
}
