import { useEffect, useState } from 'react';
import { FileMark } from '@/components/FileMark';
import { ChevronLeftIcon, ChevronRightIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Spinner } from '@/components/ui/spinner';
import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { LinkAction } from '../../core/files/links.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { readSent, type SentFile } from '../../core/message/sent.ts';

const locale = navigator.language;
export type OpenHere = (action: Extract<LinkAction, { do: 'open' | 'show' }>) => void;
type Props = { host: HostConnection; files: SentFile[]; /** Absent when its files are of another machine. */ openHere?: OpenHere };

/** The files of a message that was sent; each opens in a window that goes to the ones beside it. */
export function SentFiles({ host, files, openHere }: Props) {
  const [at, setAt] = useState<number>();
  const readable = files.filter(({ kept }) => kept !== undefined);
  const shown = at === undefined ? undefined : readable[at];
  const go = (step: number) => setAt((now) => ((now ?? 0) + step + readable.length) % readable.length);
  return (
    <div className="flex flex-wrap gap-1">
      {files.map((file) => <Button key={file.path} variant="outline" size="xs" className="max-w-60 text-foreground" disabled={file.kept === undefined} onClick={() => setAt(readable.indexOf(file))}><FileMark path={file.name} folder={file.folder} /><span className="truncate">{file.name}</span></Button>)}
      <Dialog open={shown !== undefined} onOpenChange={(open) => open || setAt(undefined)}>
        {shown && (
          <DialogContent className="flex max-h-[85vh] flex-col sm:max-w-4xl" onKeyDown={({ key }) => readable.length > 1 && (key === 'ArrowLeft' ? go(-1) : key === 'ArrowRight' && go(1))}>
            <DialogHeader><DialogTitle className="truncate pr-8">{shown.name}</DialogTitle></DialogHeader>
            <Content key={shown.path} host={host} file={shown} />
            <div className="flex flex-wrap items-center gap-2">
              {readable.length > 1 && (
                <>
                  <Button variant="outline" size="icon-sm" aria-label={copy.chatPrevious(locale)} title={copy.chatPrevious(locale)} onClick={() => go(-1)}><ChevronLeftIcon /></Button>
                  <span className="text-xs text-muted-foreground tabular-nums">{copy.chatAttachmentPosition(locale, { index: at! + 1, count: readable.length })}</span>
                  <Button variant="outline" size="icon-sm" aria-label={copy.chatNext(locale)} title={copy.chatNext(locale)} onClick={() => go(1)}><ChevronRightIcon /></Button>
                </>
              )}
              {openHere && <Button variant="outline" size="sm" className="ml-auto" onClick={() => openHere({ do: 'show', path: shown.path })}>{copy.chatShowInFinder(locale)}</Button>}
              {openHere && <Button size="sm" onClick={() => openHere({ do: 'open', path: shown.path })}>{copy.explorerOpenWithSystem(locale)}</Button>}
            </div>
          </DialogContent>
        )}
      </Dialog>
    </div>
  );
}

function Content({ host, file: { kept, name } }: { host: HostConnection; file: SentFile }) {
  const [isSecretAsked, setSecretAsked] = useState(false);
  const [file, setFile] = useState<SessionsReplies['sessionFile']>();
  const [problem, setProblem] = useState('');
  useEffect(() => {
    readSent(host, kept!, name, isSecretAsked).then(setFile, (error: Error) => setProblem(error.message));
  }, [host, kept, name, isSecretAsked]);
  return (
    <div className="flex min-h-32 flex-1 flex-col overflow-auto">
      {problem && <p role="alert" className="text-destructive">{problem}</p>}
      {file === undefined && problem === '' && <Spinner className="m-auto" />}
      {file?.state === 'image' && <img src={`data:${file.mime};base64,${file.data}`} alt={name} className="m-auto max-w-full" />}
      {file?.state === 'text' && <pre className="overflow-x-auto rounded-lg bg-muted p-3 font-mono text-xs">{file.text}</pre>}
      {file?.state === 'secret' && <p>{copy.explorerSecretLine(locale, { name })} <Button variant="outline" size="sm" onClick={() => setSecretAsked(true)}>{copy.explorerSecretShow(locale)}</Button></p>}
      {file?.state === 'missing' && <p>{copy.explorerMissingLine(locale)}</p>}
      {file?.state === 'binary' && <p>{copy.explorerBinaryLine(locale)}</p>}
    </div>
  );
}
