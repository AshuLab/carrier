import { createContext, useContext, type ReactNode } from 'react';
import { createPortal } from 'react-dom';

/** The place in the header of Settings for the buttons of the page that is open. */
export const HeaderSlot = createContext<HTMLElement | null>(null);

/** What can be done on a page as a whole, in the header of Settings. */
export function HeaderActions({ children }: { children: ReactNode }) {
  const slot = useContext(HeaderSlot);
  return slot && createPortal(children, slot);
}
