import { createContext } from 'react';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { AsideMessages } from '../../core/message/aside.ts';

/** What the box of an answer has besides its text, as every message box: the microphone and the messages put aside. */
export const Writing = createContext<{ dictation?: Dictation; openDictation?(): void; aside?: AsideMessages }>({});
