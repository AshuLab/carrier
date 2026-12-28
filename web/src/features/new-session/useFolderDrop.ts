import { useState, type DragEvent } from 'react';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { dropped } from '../../platform/local-file.ts';

/** Takes the folders that are dropped. Only the desktop app says where one is, and only this machine's host can read it: with `otherHost`, its name, none is taken. */
export function useFolderDrop(take: (folders: string[]) => void, otherHost?: string) {
  const [refused, setRefused] = useState('');
  return {
    refused,
    dropTarget: {
      onDragOver: (event: DragEvent) => {
        if (event.dataTransfer.types.includes('Files')) event.preventDefault();
      },
      onDrop: (event: DragEvent) => {
        const found = dropped(event.dataTransfer);
        if (found === undefined) return;
        event.preventDefault();
        const isTaken = found.folders.length > 0 && otherHost === undefined;
        setRefused(isTaken ? '' : found.folders.length > 0 ? copy.attachFolderOnlyThisMac(navigator.language, { host: otherHost! }) : copy.projectsDropNothing(navigator.language));
        if (isTaken) take(found.folders);
      },
    },
  };
}
