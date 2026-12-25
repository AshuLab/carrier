import { useMemo, useState } from 'react';
import { sessionFiles } from '../../core/chat/files.ts';
import type { HostConnection } from '../../core/host/host.ts';
import { useResource } from '../useResource.ts';

// With no design yet: the folder, the changes, and a file with its diff.

export function FilesPanel({ host, sessionId }: { host: HostConnection; sessionId: string }) {
  const files = useMemo(() => sessionFiles(host, sessionId), [host, sessionId]);
  const [path, setPath] = useState('');
  const [picked, setPicked] = useState<string>();
  const folder = useResource(useMemo(() => files.folder(path), [files, path]));
  const changes = useResource(files.changes);
  return (
    <aside>
      <h2>Files /{path}</h2>
      {[folder.refused, changes.refused].map((refused) => refused && <p role="alert" key={refused.message}>{refused.message}</p>)}
      {path !== '' && <button onClick={() => setPath(path.split('/').slice(0, -1).join('/'))}>Up</button>}
      <ul>
        {folder.value?.entries.map(({ name, kind, folder: leads }) => {
          const whole = path === '' ? name : `${path}/${name}`;
          return <li key={name}><button onClick={() => (kind === 'folder' || leads ? setPath(whole) : setPicked(whole))}>{name}{kind === 'folder' && '/'}</button></li>;
        })}
      </ul>
      <h2>Changes ({changes.value?.total ?? 0})</h2>
      <ul>{changes.value?.files.map((file) => <li key={file.path}><button onClick={() => setPicked(file.path)}>{file.path}</button></li>)}</ul>
      {picked && <FilePreview key={picked} files={files} path={picked} />}
    </aside>
  );
}

function FilePreview({ files, path }: { files: ReturnType<typeof sessionFiles>; path: string }) {
  const { value: content, refused } = useResource(useMemo(() => files.file(path), [files, path]));
  const { value: diff } = useResource(useMemo(() => files.diff(path), [files, path]));
  return (
    <article>
      <h3>{path}</h3>
      <pre>{refused?.message ?? (content?.state === 'text' ? content.text : content?.state)}</pre>
      <pre>{diff?.note ?? diff?.rows.map(({ sign, text }) => `${sign}${text}`).join('\n')}</pre>
    </article>
  );
}
