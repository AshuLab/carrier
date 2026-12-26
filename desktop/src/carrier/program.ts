import { join } from 'node:path';
import type { Program } from './run.ts';

/** The Carrier this app runs: the one of this clone, with the `node` of the PATH. An installed app will have its own inside. */
export const carrierProgram = (appFolder: string): Program => ({ command: 'node', args: [join(appFolder, '..', 'src', 'terminal', 'cli', 'main.ts')] });
