import { FileMark } from '@/components/FileMark';
import { RotateCwIcon, XIcon } from '@/components/icons';
import { Attachment, AttachmentAction, AttachmentActions, AttachmentContent, AttachmentDescription, AttachmentGroup, AttachmentMedia, AttachmentTitle } from '@/components/ui/attachment';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { uploaded, uploading, type AttachedFile, type Attachments } from '../../../../src/client/message/attachments.ts';

const locale = navigator.language;

/** The files of the message that is being written, and how each one goes. */
export function AttachedFiles({ files, box }: { files: AttachedFile[]; box: Attachments }) {
  if (files.length === 0) return null;
  return (
    <AttachmentGroup>
      {files.map((file) => {
        const isUploading = uploading(file);
        const state = file.problem ? 'error' : isUploading ? 'uploading' : 'done';
        return (
          <Attachment key={file.id} size="xs" state={state} data-name={file.name}>
            <AttachmentMedia>{isUploading ? <Spinner /> : <FileMark path={file.name} folder={file.folder} />}</AttachmentMedia>
            <AttachmentContent>
              <AttachmentTitle>{file.name}{file.folder && '/'}</AttachmentTitle>
              {state !== 'done' && <AttachmentDescription>{file.problem?.message ?? copy.chatAttachmentUploading(locale, { percent: uploaded(file) })}</AttachmentDescription>}
            </AttachmentContent>
            <AttachmentActions>
              {file.problem && <AttachmentAction aria-label={copy.epicsTryAgain(locale)} title={copy.epicsTryAgain(locale)} onClick={() => box.retry(file.id)}><RotateCwIcon /></AttachmentAction>}
              <AttachmentAction aria-label={copy.chatAttachmentRemove(locale, { name: file.name })} title={copy.chatAttachmentTakeOut(locale)} onClick={() => box.remove(file.id)}><XIcon /></AttachmentAction>
            </AttachmentActions>
          </Attachment>
        );
      })}
    </AttachmentGroup>
  );
}
