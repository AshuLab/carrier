import type { TextParams } from '../orchestration/text-params.ts';

/** The core said no to something the person can put right, or that a client asked wrong. */
export class AudioRefused extends Error {
  readonly code: AudioRefusal;
  readonly params: TextParams;
  constructor(code: AudioRefusal, message: string, params: TextParams = {}) {
    super(message);
    this.code = code;
    this.params = params;
  }
}
/** Every reason there is; each has its words in `design/copy` (`text.<code>`). */
export type AudioRefusal =
  | 'audio.unknownModel'
  | 'audio.notDownloaded'
  | 'audio.modelInUse'
  | 'audio.noConnection'
  | 'audio.noSpace'
  | 'audio.didNotCheck'
  | 'audio.downloadFailed'
  | 'audio.couldNotLoad'
  | 'audio.stopped'
  | 'audio.unknownStream'
  | 'audio.streamTaken'
  | 'audio.unknownVoice'
  | 'audio.wrongModel';
