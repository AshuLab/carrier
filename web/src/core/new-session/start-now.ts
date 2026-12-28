import type { Catalog } from '../../../../src/client/host/catalog.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { newSessionStore } from './new-session.ts';

/** Starts a session in a project with a first message and what the project has as its own, as the command palette does. What is being written elsewhere is left alone. */
export async function startNow(host: HostConnection, catalog: Catalog, memory: Pick<Storage, 'getItem' | 'setItem'>, folder: string, text: string) {
  const one = newSessionStore(host, catalog, memory);
  one.start();
  try {
    await one.chooseFolder(folder);
    one.setText(text);
    const sent = await one.send();
    if (sent === undefined) throw one.state().problem ?? one.state().placeProblem ?? new Error('the session could not be started');
    return sent;
  } finally {
    one.stop();
  }
}
