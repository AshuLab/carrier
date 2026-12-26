import { uploaded, uploading, type AttachedFile, type Attachments } from '../../core/message/attachments.ts';
import type { Attach } from '../attach.ts';

/** With no design yet: the files of the message that is being written, and how each one goes. */
export function AttachedFiles({ files, box, adding }: { files: AttachedFile[]; box: Attachments; adding: Attach }) {
  return (
    <>
      <input type="file" multiple aria-label="Attach files" onChange={adding.pick} />
      {adding.refused && <p role="alert">{adding.refused}</p>}
      <ul>
        {files.map((file) => (
          <li key={file.id}>
            {file.name}{file.folder && '/'} {file.problem?.message ?? (uploading(file) ? `${uploaded(file)}%` : 'ready')}{' '}
            {file.problem && <button type="button" onClick={() => box.retry(file.id)}>Try again</button>}
            <button type="button" onClick={() => box.remove(file.id)}>Remove</button>
          </li>
        ))}
      </ul>
    </>
  );
}
