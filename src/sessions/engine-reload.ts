import { carrierHome, enginePlacesOf } from '../config/places.ts';
import type { TextParams } from '../orchestration/text-params.ts';
import { connectControl, ControlRefused, ControlUnreachable } from '../terminal/cli/control-client.ts';

/** What the running engine did with a file that was just written (ADR 0053): it read it, it kept its settings for a reason, or no engine answers (it reads the file when it starts). */
export type EngineAnswer =
  | { engine: 'applied' | 'notRunning' }
  | { engine: 'refused'; engineReason: { error: string; code?: string; params: TextParams } };

/** What a request that wrote `engine.json` answers beside what it saved: the engine ran on the file, kept its settings and says why (a text code, its params and its words), or was not there to be asked. */
export type EngineOutcome = { engine: 'applied' | 'notRunning' } | { engine: 'refused'; reason: { code: string; params: TextParams; error: string } };

/** Asks the engine of the Carrier folder to read `engine.json` and `providers.json` again, and says what it answered. Never throws: the file is written either way. */
export async function reloadEngine(folder = carrierHome()): Promise<EngineAnswer> {
  const silent = { engine: 'refused', engineReason: { error: 'The engine did not answer, so it may not have applied the change', code: 'providers.engineNoAnswer', params: {} } } as const;
  let client;
  try {
    client = await connectControl(enginePlacesOf(folder).socket, { timeoutMs: 3000 });
  } catch (error) {
    if (error instanceof ControlUnreachable === false) throw error;
    return error.reason === 'not-running' ? { engine: 'notRunning' } : silent;
  }
  try {
    // an engine that predates `reload` reads the files when it restarts
    if (client.hello.capabilities.includes('reload') === false) return { engine: 'notRunning' };
    await client.request('reload');
    return { engine: 'applied' };
  } catch (error) {
    if (error instanceof ControlRefused) return { engine: 'refused', engineReason: { error: error.message, ...(error.code !== undefined && { code: error.code }), params: error.params } };
    return silent;
  } finally {
    client.close();
  }
}

/** Whether an engine answers on its socket in the Carrier folder, as `reloadEngine` finds out before it asks for the reload. Never throws for an engine that is not there. */
export async function engineRunning(folder = carrierHome()): Promise<boolean> {
  try {
    (await connectControl(enginePlacesOf(folder).socket, { timeoutMs: 3000 })).close();
    return true;
  } catch (error) {
    if (error instanceof ControlUnreachable === false) throw error;
    return false;
  }
}

/** What a request that wrote `providers.json` answers: the part it saved, and what the engine did with the file. */
export const withEngine = async <T extends object>(written: T, folder = carrierHome()) => ({ ...written, ...(await reloadEngine(folder)) });

/** What a request that wrote `engine.json` answers: the part it saved and what the engine did. */
export async function withEngineOutcome<T extends object>(written: T, folder = carrierHome()): Promise<T & EngineOutcome> {
  const answer = await reloadEngine(folder);
  if (answer.engine !== 'refused') return { ...written, engine: answer.engine };
  const { error, code = 'request.refused', params } = answer.engineReason;
  return { ...written, engine: 'refused', reason: { code, params, error } };
}
