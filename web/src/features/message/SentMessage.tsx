import { FileIcon, FolderIcon } from 'lucide-react';
import { useMemo, useState } from 'react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger } from '@/components/ui/dialog';
import type { SessionsReplies } from '../../connection/protocol.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { HostConnection } from '../../core/host/host.ts';
import { splitQuote } from '../../core/message/composing.ts';
import { readSent, sentMessage, type SentFile } from '../../core/message/sent.ts';

const locale = navigator.language;

/** A message of the person: what it answers to, its words and its files. */
export function SentMessage({ host, message }: { host: HostConnection; message: string }) {
  const { quote, text, files } = useMemo(() => {
    const { text: whole, files: sent } = sentMessage(message);
    const { quote: answered, rest } = splitQuote(whole);
    return { quote: answered, text: rest, files: sent };
  }, [message]);
  return (
    <div className="flex flex-col gap-2">
      {quote && <blockquote className="line-clamp-3 border-l-2 border-current/30 pl-2 opacity-70">{quote}</blockquote>}
      {text && <p className="text-(length:--chat-size) leading-(--chat-line) whitespace-pre-wrap">{text}</p>}
      {files.length > 0 && <div className="flex flex-wrap gap-1">{files.map((file) => <OneFile key={file.path} host={host} file={file} />)}</div>}
    </div>
  );
}

function OneFile({ host, file: { name, folder, kept } }: { host: HostConnection; file: SentFile }) {
  const [file, setFile] = useState<SessionsReplies['sessionFile']>();
  const [problem, setProblem] = useState('');
  const read = (secret = false) => {
    setProblem('');
    readSent(host, kept!, name, secret).then(setFile, (error: Error) => setProblem(error.message));
  };
  const face = <>{folder ? <FolderIcon /> : <FileIcon />}<span className="truncate">{name}</span></>;
  const chip = <Button variant="outline" size="xs" className="max-w-60 text-foreground" disabled={kept === undefined} />;
  if (kept === undefined) return <Button variant="outline" size="xs" className="max-w-60 text-foreground" disabled>{face}</Button>;
  return (
    <Dialog onOpenChange={(open) => open && file === undefined && read()}>
      <DialogTrigger render={chip}>{face}</DialogTrigger>
      <DialogContent className="max-h-[85vh] overflow-auto sm:max-w-4xl">
        <DialogHeader><DialogTitle className="truncate pr-8">{name}</DialogTitle></DialogHeader>
        {problem && <p role="alert" className="text-destructive">{problem}</p>}
        {file?.state === 'image' && <img src={`data:${file.mime};base64,${file.data}`} alt={name} className="max-w-full" />}
        {file?.state === 'text' && <pre className="overflow-x-auto rounded-lg bg-muted p-3 font-mono text-xs">{file.text}</pre>}
        {file?.state === 'secret' && <p>{copy.explorerSecretLine(locale, { name })} <Button variant="outline" size="sm" onClick={() => read(true)}>{copy.explorerSecretShow(locale)}</Button></p>}
        {file?.state === 'missing' && <p>{copy.explorerMissingLine(locale)}</p>}
        {file?.state === 'binary' && <p>{copy.explorerBinaryLine(locale)}</p>}
      </DialogContent>
    </Dialog>
  );
}
