import { useEffect, useLayoutEffect, useRef, useState, useSyncExternalStore, type RefObject } from 'react';
import type { Dictation } from '../../core/dictation/dictation.ts';

const none = () => () => {};
/** The dictation of one box, whose text goes where its cursor is. `owner` tells it from the ones of the other boxes. */
export function useBoxDictation(dictation: Dictation | undefined, owner: string, field: RefObject<HTMLTextAreaElement | null>, text: string, setText: (text: string) => void) {
  const session = dictation?.session;
  const state = useSyncExternalStore(session?.subscribe ?? none, () => session?.state());
  const missing = useSyncExternalStore(dictation?.subscribeMissing ?? none, () => (dictation ? dictation.missing() : 'off'));
  const now = useRef(text);
  const [caret, setCaret] = useState<number>();
  const next = useRef<number>(undefined);
  useLayoutEffect(() => {
    now.current = text;
  }, [text]);
  useLayoutEffect(() => {
    if (caret !== undefined) field.current?.setSelectionRange(caret, caret);
    next.current = undefined;
    setCaret(undefined);
  }, [caret, field]);
  useEffect(() => () => session?.stop(owner), [session, owner]);
  const isMine = state?.owner === owner && state.status !== 'idle';
  return {
    missing,
    status: isMine ? state.status : ('idle' as const),
    modelReady: state?.modelReady === true,
    slow: state?.slow === true,
    problem: state?.failure?.owner === owner ? state.failure.cause.message : undefined,
    levels: session?.levels,
    dismiss: () => session?.dismissFailure(),
    start: () => dictation?.dictate({
      owner,
      text: () => now.current,
      caret: () => next.current ?? field.current?.selectionStart ?? now.current.length,
      put: (words, at) => {
        if (words === now.current) return;
        [now.current, next.current] = [words, at];
        setText(words);
        setCaret(at);
      },
    }),
    /** Ends it, with its last words still to come; false when there is none here. */
    stop: () => {
      if (isMine) session!.stop(owner);
      return isMine;
    },
    cancel: () => {
      if (isMine) session!.cancel();
      return isMine;
    },
  };
}
export type BoxDictation = ReturnType<typeof useBoxDictation>;
