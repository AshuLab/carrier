import { Problem } from '@/components/Notice';
import { DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { Projects } from '../../../core/projects/projects.ts';
import { FolderBrowser } from '../../new-session/FolderBrowser.tsx';
import { GitHubList } from '../../new-session/GitHubList.tsx';
import { NewProject } from '../../new-session/NewProject.tsx';
import { useFolderDrop } from '../../new-session/useFolderDrop.ts';
import { problemOf } from './project-words.ts';

const locale = navigator.language;

/** A project of a folder of the host, of a repository of GitHub or of nothing yet. */
export function AddProject({ host, store, close, otherHost, problem }: { host: Host; store: Projects; close(): void; otherHost?: string; problem?: Error }) {
  const done = (made: Promise<unknown>) => void made.then((answer) => answer !== undefined && close());
  const addAll = async (folders: string[]) => {
    for (const folder of folders) if ((await store.add(folder)) === undefined) return undefined;
    return folders;
  };
  const { refused, dropTarget } = useFolderDrop((folders) => done(addAll(folders)), otherHost);
  return (
    <div className="flex min-w-0 flex-col gap-4" {...dropTarget}>
      <DialogHeader><DialogTitle>{copy.projectsSheetTitleSettings(locale)}</DialogTitle><DialogDescription>{copy.projectsSheetNoProjectsLineSettings(locale)}</DialogDescription></DialogHeader>
      {(problem || refused) && <Problem>{problem ? problemOf(problem) : refused}</Problem>}
      <Tabs defaultValue="folder">
        <TabsList>
          <TabsTrigger value="folder">{copy.projectsOpenFolderTitle(locale)}</TabsTrigger>
          <TabsTrigger value="github">{copy.projectsGitHub(locale)}</TabsTrigger>
          <TabsTrigger value="new">{copy.projectsNewTitle(locale)}</TabsTrigger>
        </TabsList>
        <TabsContent value="folder"><FolderBrowser host={host} words={copy.projectsBrowseAdd} pick={(folder) => done(store.add(folder))} /></TabsContent>
        <TabsContent value="github"><GitHubList host={host} clonesNow pick={(repo, parent) => done(store.clone(repo, parent))} /></TabsContent>
        <TabsContent value="new"><NewProject host={host} makesNow pick={(name, parent) => done(store.create(name, parent))} /></TabsContent>
      </Tabs>
    </div>
  );
}
