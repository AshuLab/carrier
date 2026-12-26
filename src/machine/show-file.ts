import { stat } from 'node:fs/promises';
import { dirname } from 'node:path';
import type { ProgramsHost } from './programs.ts';
import { MachineRefused } from './refused.ts';

/** Shows a file or a folder in the file manager: picked in Finder; on Linux, the folder it is in. */
export async function showFile({ system, run }: Pick<ProgramsHost, 'system' | 'run'>, path: string): Promise<void> {
  const found = await stat(path).catch(() => undefined);
  if (found === undefined) throw new MachineRefused('There is no such file any more', 'file.missing', { path });
  const { code } = system === 'darwin' ? await run('/usr/bin/open', ['-R', path], 10_000) : await run('xdg-open', [found.isDirectory() ? path : dirname(path)], 10_000);
  if (code !== 0) throw new MachineRefused('The file manager could not be opened', 'file.notShown', { path });
}
