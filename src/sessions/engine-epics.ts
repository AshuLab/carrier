import { carrierHome, enginePlacesOf } from '../config/places.ts';
import type { ControlSnapshot } from '../status/types.ts';
import { connectControl, ControlRefused, ControlUnreachable } from '../terminal/cli/control-client.ts';

/** The epics the engine of the Carrier folder is running now; `unknown` when an engine is there and did not say. */
export type RunningEpics = { repo: string; issue: number; branch: string | null }[] | 'unknown';

/** Never throws for an engine that is not there: none running means no epic is. */
export async function runningEpics(folder = carrierHome()): Promise<RunningEpics> {
  let client;
  try {
    client = await connectControl(enginePlacesOf(folder).socket, { timeoutMs: 3000 });
  } catch (error) {
    if (error instanceof ControlUnreachable === false) throw error;
    return error.reason === 'not-running' ? [] : 'unknown';
  }
  try {
    const snapshot = (await client.request('snapshot')) as ControlSnapshot;
    return snapshot.epics.filter((epic) => epic.status === 'running').map(({ repo, issue, branch }) => ({ repo, issue, branch }));
  } catch (error) {
    if (error instanceof ControlRefused === false && error instanceof ControlUnreachable === false) throw error;
    return 'unknown';
  } finally {
    client.close();
  }
}
