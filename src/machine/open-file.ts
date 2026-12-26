import { access, constants, realpath, stat } from 'node:fs/promises';
import { extname } from 'node:path';
import type { ProgramsHost } from './programs.ts';
import { MachineRefused } from './refused.ts';
import { showFile } from './show-file.ts';

/** What is only read: text and code no program runs by opening it, images, documents, recordings and data. */
const readable = new Set(
  ('txt md markdown log json jsonl xml yaml yml toml csv tsv diff patch html css ts tsx swift c h cpp hpp rs go java kt sql ' +
    'png jpg jpeg gif webp heic tiff bmp svg pdf mp3 m4a wav aac flac mp4 mov m4v webm docx xlsx pptx odt ods odp rtf').split(' ').map((one) => `.${one}`),
);

/**
 * Opens a folder, or a file in the program this machine has for it. An agent wrote its name, so anything that could run is only shown where it is: `opened` says which.
 * What it is, is asked of the file itself and not of a link to it.
 */
export async function openFile(host: Pick<ProgramsHost, 'system' | 'run'>, path: string): Promise<{ opened: boolean }> {
  const real = await realpath(path).catch(() => undefined);
  const found = real === undefined ? undefined : await stat(real).catch(() => undefined);
  if (real === undefined || found === undefined) throw new MachineRefused('There is no such file any more', 'file.missing', { path });
  const runs = await access(real, constants.X_OK).then(() => true, () => false);
  const extension = extname(real).toLowerCase();
  const isSafe = found.isDirectory() ? extension === '' : found.isFile() && runs === false && readable.has(extension); // on a Mac an app is a folder with an extension
  if (isSafe === false) {
    await showFile(host, path);
    return { opened: false };
  }
  const { code } = await host.run(host.system === 'darwin' ? '/usr/bin/open' : 'xdg-open', [real], 10_000);
  if (code !== 0) throw new MachineRefused('The file could not be opened', 'file.notOpened', { path });
  return { opened: true };
}
