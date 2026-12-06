import { readFileSync } from 'node:fs';

// src/protocol and dist/protocol both sit two folders under the package root.
/** The version of the installed package: what a hello says and what a front-end compares with its own. */
export const version = (JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8')) as { version: string }).version;
