import type { TextParams } from '../orchestration/text-params.ts';

/** Something the person can put right: `code` and `params` are for the front-end's own words, the message is in English. */
export class MachineRefused extends Error {
  readonly code: string | undefined;
  readonly params: TextParams;
  constructor(message: string, code?: string, params: TextParams = {}) {
    super(message);
    this.code = code;
    this.params = params;
  }
}
