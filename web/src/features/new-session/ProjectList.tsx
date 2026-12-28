import { useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { FlaskConicalIcon, FolderGitIcon, SearchIcon } from '@/components/icons';
import { Problem } from '@/components/Notice';
import { Badge } from '@/components/ui/badge';
import { Input } from '@/components/ui/input';
import type { Host } from '../../core/app/hosts.ts';
import { fold } from '../../core/base/fold.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { ProjectIcon } from '../projects/ProjectIcon.tsx';
import { Pick, PickList } from './PickList.tsx';

const locale = navigator.language;

/** The projects of the host, and a folder of no project. */
export function ProjectList({ host, chosen }: { host: Host; chosen(): void }) {
  const { catalog, newSession: store } = host;
  const { projects, projectsRefused, offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const { place } = useSyncExternalStore(store.subscribe, store.state);
  const [typed, setTyped] = useState('');
  const words = fold(typed.trim());
  const shown = projects.filter(({ hidden, name, repo, path }) => hidden !== true && [name, repo, path].some((one) => one && fold(one).includes(words)));
  const pick = (choose: () => unknown) => () => {
    void choose();
    chosen();
  };
  const hasScratch = offers?.scratch === true && words === '';
  const current = <Badge variant="secondary">{copy.projectsSheetCurrent(locale)}</Badge>;
  return (
    <div className="flex flex-col gap-2">
      <Input type="search" autoFocus aria-label={copy.projectsSearch(locale)} placeholder={copy.projectsSearch(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} />
      {projectsRefused && <Problem>{projectsRefused.message}</Problem>}
      <PickList>
        {hasScratch && <Pick icon={<FlaskConicalIcon />} stacked words={copy.sessionScratch(locale)} detail={copy.newSessionScratchNote(locale)} end={place?.kind === 'scratch' && current} pick={pick(store.chooseScratch)} />}
        {shown.map((project) => {
          const isGone = project.status === 'notFound';
          const mark = isGone ? <Badge variant="destructive">{copy.projectsSheetNotFound(locale)}</Badge> : place && place.kind !== 'scratch' && place.folder === project.path && current;
          return <Pick key={project.path} icon={<ProjectIcon host={host} project={project} path={project.path} name={project.name ?? project.path.split('/').at(-1) ?? ''} />} stacked words={project.name ?? project.path.split('/').at(-1)} detail={project.repo ? copy.projectsSheetProjectDetail(locale, { repo: project.repo, path: project.path }) : project.path} end={mark} off={isGone} pick={pick(() => store.chooseFolder(project.path))} />;
        })}
        {shown.length === 0 && <li>{words === '' ? <EmptyState icon={<FolderGitIcon />} title={copy.projectsSheetNoProjects(locale)} line={copy.projectsSheetNoProjectsLineNewSession(locale)} /> : <EmptyState icon={<SearchIcon />} title={copy.projectsNothingMatches(locale)} line={copy.projectsNothingMatchesLine(locale)} />}</li>}
      </PickList>
    </div>
  );
}
