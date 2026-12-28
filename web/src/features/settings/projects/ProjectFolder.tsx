import { useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import type { ListedProject } from '../../../connection/protocol.ts';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { copyPath } from '../../files/copy-path.ts';
import { FolderBrowser } from '../../new-session/FolderBrowser.tsx';
import { projectName } from './project-words.ts';

const locale = navigator.language;
type Props = { host: Host; project: ListedProject; problem?: string; /** Shows it, when it is on this machine. */ show?(): void; move(folder: string): Promise<unknown> };

/** Where a project is on the disk and on GitHub. */
export function ProjectFolder({ host, project: { path, repo, name: own }, problem, show, move }: Props) {
  const name = projectName({ path, name: own });
  return (
    <RowGroup title={copy.projectsLocation(locale)}>
      <Row title={copy.projectsFolder(locale)} detail={<span className="font-mono">{path}</span>} problem={problem}>
        <Button size="sm" variant="outline" onClick={() => void copyPath(path)}>{copy.projectsCopyPath(locale)}</Button>
        {show && <Button size="sm" variant="outline" onClick={show}>{copy.watchingReveal(locale)}</Button>}
        <Locate {...{ host, name, move }} />
      </Row>
      {repo && <Row title={copy.projectsGitHub(locale)} detail={repo}><Button size="sm" variant="outline" nativeButton={false} render={<a href={`https://github.com/${repo}`} target="_blank" rel="noreferrer noopener" />}>{copy.projectsOpenGitHub(locale)}</Button></Row>}
    </RowGroup>
  );
}

/** Says where the folder of a project is now. */
export function Locate({ host, name, move }: { host: Host; name: string; move(folder: string): Promise<unknown> }) {
  const [isOpen, setOpen] = useState(false);
  return (
    <>
      <Button size="sm" variant="outline" onClick={() => setOpen(true)}>{copy.projectsLocate(locale)}</Button>
      <Dialog open={isOpen} onOpenChange={setOpen}>
        <DialogContent className="sm:max-w-xl">
          <DialogHeader><DialogTitle>{copy.projectsLocateMessage(locale, { name })}</DialogTitle></DialogHeader>
          <FolderBrowser host={host} words={copy.projectsLocatePrompt} pick={(folder) => void move(folder).then(() => setOpen(false))} />
        </DialogContent>
      </Dialog>
    </>
  );
}
