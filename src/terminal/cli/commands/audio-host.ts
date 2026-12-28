import { createScopedLogger } from '@ashulab/universal-logger';
import { AudioHostBusy, startAudioHost } from '../../../audio/host.ts';
import { CliError } from '../cli-error.ts';

/** `carrier audio-host`: the audio core in the foreground, from the Carrier folder alone, until a `stop` request, the idle exit or a signal. */
export async function audioHostCommand() {
  try {
    await startAudioHost();
  } catch (error) {
    if (error instanceof AudioHostBusy) throw new CliError(1, error.message);
    createScopedLogger('cli').error('audio core failed to start', error);
    throw new CliError(1, `the audio core failed to start: ${error instanceof Error ? error.message : String(error)}`);
  }
  process.stdout.write(`Audio core running (pid ${process.pid}).\n`);
}
