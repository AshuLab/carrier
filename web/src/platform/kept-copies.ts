import type { CopyFacts, CopyFiles } from '../../../src/client/base/copies.ts';
import { settled } from './settled.ts';

const [TEXTS, FACTS] = ['texts', 'facts'];

/** The copies in the browser's database, each with its size beside it so that they are counted without reading them. */
export function browserCopies(): CopyFiles {
  const within = async <Value>(mode: IDBTransactionMode, act: (transaction: IDBTransaction) => IDBRequest<Value> | void) => {
    const opening = indexedDB.open('carrier-copies', 1); // the number is of the format too: what is kept in another is dropped
    opening.onupgradeneeded = () => {
      for (const name of [...opening.result.objectStoreNames]) opening.result.deleteObjectStore(name);
      opening.result.createObjectStore(TEXTS!);
      opening.result.createObjectStore(FACTS!, { keyPath: 'key' });
    };
    const database = await settled(opening);
    try {
      const transaction = database.transaction([TEXTS!, FACTS!], mode);
      const done = new Promise<void>((resolve, reject) => {
        transaction.oncomplete = () => resolve();
        transaction.onabort = () => reject(transaction.error);
      });
      const request = act(transaction);
      const [value] = await Promise.all([request && settled(request), done]);
      return value;
    } finally {
      database.close();
    }
  };
  return {
    read: async (key) => (await within('readonly', (all) => all.objectStore(TEXTS!).get(key) as IDBRequest<string | undefined>)) || undefined,
    write: (facts, text) => within('readwrite', (all) => {
      all.objectStore(TEXTS!).put(text, facts.key);
      all.objectStore(FACTS!).put(facts);
    }),
    remove: (keys) => within('readwrite', (all) => {
      for (const key of keys) for (const name of [TEXTS!, FACTS!]) all.objectStore(name).delete(key);
    }),
    list: async () => (await within('readonly', (all) => all.objectStore(FACTS!).getAll() as IDBRequest<CopyFacts[]>)) ?? [],
  };
}
