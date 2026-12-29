import type { LocalFile } from '../../../src/client/message/attachments.ts';

/** A file of the browser as the core reads it. */
export const localFile = (file: File, name = file.name): LocalFile => ({ name, size: file.size, read: async (from, to) => new Uint8Array(await file.slice(from, to).arrayBuffer()) });

/** What the person dropped or pasted. A browser never says where a folder is. */
export type Given = { files: LocalFile[]; folders: string[]; foldersNowhere: number };

const hasFiles = (data: DataTransfer | null): data is DataTransfer => data !== null && data.types.includes('Files');

/** Undefined when there is no file in it. It has to be read at once: the browser takes it away after the event. */
function given(data: DataTransfer, nameOf = (file: File) => file.name): Given | undefined {
  if (hasFiles(data) === false) return undefined;
  const found: Given = { files: [], folders: [], foldersNowhere: 0 };
  for (const item of data.items) {
    const file = item.kind === 'file' ? item.getAsFile() : null;
    if (file === null) continue;
    if (item.webkitGetAsEntry()?.isDirectory !== true) {
      found.files.push(localFile(file, nameOf(file)));
      continue;
    }
    const path = window.carrierDesktop?.pathOf(file);
    if (path) found.folders.push(path);
    else found.foldersNowhere += 1;
  }
  return found;
}
export const dropped = (data: DataTransfer) => given(data);

/** An image of the clipboard has no name of its own: the browser calls every one the same. */
function pastedName({ name }: File): string {
  if (name !== 'image.png') return name;
  const now = new Date();
  const two = (part: number) => String(part).padStart(2, '0');
  return `Image ${now.getFullYear()}-${two(now.getMonth() + 1)}-${two(now.getDate())} at ${two(now.getHours())}.${two(now.getMinutes())}.${two(now.getSeconds())}.png`;
}
/** Words copied with their format, as from a spreadsheet, can bring a picture of themselves: those are words. */
export const pasted = (data: DataTransfer) => (data.types.includes('text/plain') && data.types.includes('text/html') ? undefined : given(data, pastedName));

/** A file dropped where nothing takes it would open in the place of the page. */
export function keepPage(): void {
  for (const kind of ['dragover', 'drop'] as const) {
    addEventListener(kind, (event) => {
      if (event.defaultPrevented || hasFiles(event.dataTransfer) === false) return;
      event.preventDefault();
      event.dataTransfer!.dropEffect = 'none';
    });
  }
}
