import { useState } from 'react';
import { CopyIcon, ExternalLinkIcon, FolderIcon } from '@/components/icons';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import type { ListedProject } from '../../../../../src/client/connection/protocol.ts';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { copyPath } from '../../files/copy-path.ts';
import { FolderBrowser } from '../../new-session/FolderBrowser.tsx';

const locale = navigator.language;
type Props = { project: ListedProject; problem?: string; /** Shows it, when it is on this machine. */ show?(): void };

/** Where a project is on the disk and on GitHub. */
export function ProjectFolder({ project: { path, repo }, problem, show }: Props) {
  return (
    <RowGroup title={copy.projectsLocation(locale)}>
      <Row title={copy.projectsFolder(locale)} note={path} problem={problem}>
        {show ? <Button size="sm" variant="secondary" onClick={show}><FolderIcon />{copy.projectsReveal(locale)}</Button> : <Button size="sm" variant="secondary" onClick={() => void copyPath(path)}><CopyIcon />{copy.projectsCopyPath(locale)}</Button>}
      </Row>
      {repo && <Row title={copy.projectsGitHub(locale)} note={repo}><Button size="sm" variant="secondary" nativeButton={false} render={<a href={`https://github.com/${repo}`} target="_blank" rel="noreferrer noopener" />}><ExternalLinkIcon />{copy.projectsOpenGitHub(locale)}</Button></Row>}
    </RowGroup>
  );
}

/** Says where the folder of a project is now. */
export function Locate({ host, name, move }: { host: Host; name: string; move(folder: string): Promise<unknown> }) {
  const [isOpen, setOpen] = useState(false);
  return (
    <>
      <Button size="sm" variant="secondary" onClick={() => setOpen(true)}>{copy.projectsLocate(locale)}</Button>
      <Dialog open={isOpen} onOpenChange={setOpen}>
        <DialogContent className="sm:max-w-xl">
          <DialogHeader><DialogTitle>{copy.projectsLocateMessage(locale, { name })}</DialogTitle></DialogHeader>
          <FolderBrowser host={host} words={copy.projectsLocatePrompt} pick={(folder) => void move(folder).then(() => setOpen(false))} />
        </DialogContent>
      </Dialog>
    </>
  );
}
