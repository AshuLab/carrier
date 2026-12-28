import { useState, type ChangeEvent, type DragEvent } from 'react';
import * as copy from '../../../src/client/copy/copy.generated.ts';
import type { Attachments } from '../../../src/client/message/attachments.ts';
import { dropped, localFile, pasted, type Given } from '../platform/local-file.ts';

/** The ways a file gets into a message box. `otherHost` is the name of the host when it is not this machine, whose folders it cannot read; `noFolders` says why no folder goes in this box. */
export function useAttach(box: Attachments, otherHost?: string, noFolders?: string) {
  const [refused, setRefused] = useState('');
  const take = (given: Given | undefined): boolean => {
    if (given === undefined) return false;
    const { files, folders, foldersNowhere } = given;
    if (files.length > 0) box.attach(files);
    const refusal = noFolders ?? (otherHost && copy.attachFolderOnlyThisMac(navigator.language, { host: otherHost }));
    if (refusal === undefined) folders.forEach(box.attachFolder);
    setRefused(refusal !== undefined && folders.length + foldersNowhere > 0 ? refusal : foldersNowhere > 0 ? 'A browser does not say where a folder is. Attach the files in it.' : '');
    return true;
  };
  return {
    refused,
    pick: ({ target }: ChangeEvent<HTMLInputElement>) => {
      box.attach([...(target.files ?? [])].map((file) => localFile(file)));
      target.value = ''; // so that the same file can be picked again
    },
    /** Whether there were files in it. */
    paste: (data: DataTransfer) => take(pasted(data)),
    dropTarget: {
      onDragOver: (event: DragEvent) => {
        if (event.dataTransfer.types.includes('Files')) event.preventDefault();
      },
      onDrop: (event: DragEvent) => {
        if (take(dropped(event.dataTransfer))) event.preventDefault();
      },
    },
  };
}
export type Attach = ReturnType<typeof useAttach>;
