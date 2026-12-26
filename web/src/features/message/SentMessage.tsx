import { useMemo, useState } from 'react';
import type { SessionsReplies } from '../../connection/protocol.ts';
import type { HostConnection } from '../../core/host/host.ts';
import { readSent, sentMessage, type SentFile } from '../../core/message/sent.ts';

/** With no design yet: a message of the person, its files apart from its words. */
export function SentMessage({ host, message }: { host: HostConnection; message: string }) {
  const { text, files } = useMemo(() => sentMessage(message), [message]);
  return <>{text}{files.map((file) => <OneFile key={file.path} host={host} file={file} />)}</>;
}

function OneFile({ host, file: { name, folder, kept } }: { host: HostConnection; file: SentFile }) {
  const [file, setFile] = useState<SessionsReplies['sessionFile']>();
  const [problem, setProblem] = useState('');
  const read = (secret = false) => {
    setProblem('');
    readSent(host, kept!, name, secret).then(setFile, (error: Error) => setProblem(error.message));
  };
  if (kept === undefined) return <span> [{name}{folder && '/'}]</span>;
  return (
    <span>
      {' '}<button type="button" onClick={() => (file ? setFile(undefined) : read())}>{name}</button>
      {problem && <span role="alert">{problem}</span>}
      {file?.state === 'image' && <img src={`data:${file.mime};base64,${file.data}`} alt={name} />}
      {file?.state === 'text' && <pre>{file.text}</pre>}
      {file?.state === 'secret' && <button type="button" onClick={() => read(true)}>Show it</button>}
      {file && file.state !== 'image' && file.state !== 'text' && ` ${file.state}`}
    </span>
  );
}
