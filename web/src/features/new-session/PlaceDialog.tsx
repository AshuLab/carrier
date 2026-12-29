import { ChevronsUpDownIcon } from '@/components/icons';
import { cn } from 'cn';
import { useState, useSyncExternalStore } from 'react';
import { Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger } from '@/components/ui/dialog';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { FolderBrowser } from './FolderBrowser.tsx';
import { GitHubList } from './GitHubList.tsx';
import { NewProject } from './NewProject.tsx';
import { ProjectList } from './ProjectList.tsx';
import { useFolderDrop } from './useFolderDrop.ts';

const locale = navigator.language;

/** Where the session will work: a project, a folder of the host, a repository of GitHub, a new project or none. */
export function PlaceDialog({ host, otherHost }: { host: Host; otherHost?: string }) {
  const { newSession: store, catalog } = host;
  const { place } = useSyncExternalStore(store.subscribe, store.state);
  const { projects } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const [isOpen, setOpen] = useState(false);
  const known = place && place.kind !== 'scratch' ? projects.find(({ path, repo }) => path === place.folder || (place.kind === 'repo' && repo === place.repo))?.name : undefined;
  const words = place === undefined ? copy.newSessionChooseWorkspace(locale) : place.kind === 'scratch' ? copy.sessionScratch(locale) : place.kind === 'repo' ? (known ?? place.repo) : place.kind === 'project' ? place.name : (known ?? place.folder.split('/').at(-1));
  const close = () => setOpen(false);
  const pick = (choose: (place: string) => unknown) => (place: string) => {
    void choose(place);
    close();
  };
  const { refused, dropTarget } = useFolderDrop(([folder]) => pick(store.chooseFolder)(folder!), otherHost);
  return (
    <Dialog open={isOpen} onOpenChange={setOpen}>
      <DialogTrigger render={<Button variant="secondary" size="sm" className={cn('max-w-72', place === undefined && 'text-amber-700 dark:text-amber-400')} />} aria-label={`${copy.newSessionWorkspace(locale)}: ${words}`}><span className="truncate">{words}</span><ChevronsUpDownIcon className="text-muted-foreground" /></DialogTrigger>
      <DialogContent className="sm:max-w-xl" {...dropTarget}>
        <DialogHeader><DialogTitle>{copy.projectsSheetTitleNewSession(locale)}</DialogTitle></DialogHeader>
        {refused && <Problem>{refused}</Problem>}
        <Tabs defaultValue="projects">
          <TabsList>
            <TabsTrigger value="projects">{copy.projectsSheetProjects(locale)}</TabsTrigger>
            <TabsTrigger value="folder">{copy.projectsOpenFolderTitle(locale)}</TabsTrigger>
            <TabsTrigger value="github">{copy.projectsGitHub(locale)}</TabsTrigger>
            <TabsTrigger value="new">{copy.projectsNewTitle(locale)}</TabsTrigger>
          </TabsList>
          <TabsContent value="projects"><ProjectList host={host} chosen={close} /></TabsContent>
          <TabsContent value="folder"><FolderBrowser host={host} pick={pick(store.chooseFolder)} /></TabsContent>
          <TabsContent value="github"><GitHubList host={host} pick={pick(store.chooseRepo)} /></TabsContent>
          <TabsContent value="new"><NewProject host={host} pick={pick(store.chooseNewProject)} /></TabsContent>
        </Tabs>
      </DialogContent>
    </Dialog>
  );
}
