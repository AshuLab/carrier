import { carrierHome } from '../config/places.ts';
import { addAccount, editAccount, removeAccount, setAccounts, setTextGenerator } from '../config/providers-edit.ts';
import { withEngine } from './engine-reload.ts';
import type { ChatControls } from './server.ts';

/**
 * The five requests that write `providers.json` (ADR 0053), each answering the part it saved and what the engine did with the file. The sessions service answers them on its socket and `carrier config` runs them when no host does.
 * `written` is called once the file is written and before the engine is asked to read it: the sessions service tells the connections that subscribed to the offers (ADR 0079) there.
 */
export const providersRequests = (folder = carrierHome(), written: () => void = () => {}) => {
  const announced = <T extends object>(saved: T): T => {
    written();
    return saved;
  };
  return {
    setAccounts: ({ accounts }) => withEngine(announced(setAccounts(accounts, folder)), folder),
    addAccount: ({ account }) => withEngine(announced(addAccount(account, folder)), folder),
    editAccount: ({ name, changes }) => withEngine(announced(editAccount(name, changes, folder)), folder),
    removeAccount: ({ name }) => withEngine(announced(removeAccount(name, folder)), folder),
    setTextGenerator: ({ choice }) => withEngine(announced(setTextGenerator(choice, folder)), folder),
  } satisfies Pick<ChatControls, 'setAccounts' | 'addAccount' | 'editAccount' | 'removeAccount' | 'setTextGenerator'>;
};
