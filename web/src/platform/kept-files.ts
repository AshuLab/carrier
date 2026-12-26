import type { KeptFiles } from '../core/message/aside.ts';
import { localFile } from './local-file.ts';

const NAME = 'files';
const settled = <Value>(request: IDBRequest<Value>) =>
  new Promise<Value>((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });

/** The browser's database, where a file outlives the page. */
export function browserFiles(): KeptFiles {
  const open = () => {
    const request = indexedDB.open('carrier', 1);
    request.onupgradeneeded = () => request.result.createObjectStore(NAME);
    return settled(request);
  };
  const within = async <Value>(mode: IDBTransactionMode, ask: (files: IDBObjectStore) => IDBRequest<Value>) => {
    const database = await open();
    try {
      const transaction = database.transaction(NAME, mode);
      const done = new Promise<void>((resolve, reject) => {
        transaction.oncomplete = () => resolve();
        transaction.onabort = () => reject(transaction.error);
      });
      const [value] = await Promise.all([settled(ask(transaction.objectStore(NAME))), done]);
      return value;
    } finally {
      database.close();
    }
  };
  return {
    put: async (id, files) => {
      const copies = await Promise.all(files.map(async ({ name, size, read }) => new File([(await read(0, size)) as Uint8Array<ArrayBuffer>], name)));
      await within('readwrite', (all) => all.put(copies, id));
    },
    take: async (id) => ((await within('readonly', (all) => all.get(id) as IDBRequest<File[] | undefined>)) ?? []).map((file) => localFile(file)),
    remove: async (id) => void (await within('readwrite', (all) => all.delete(id))),
  };
}
