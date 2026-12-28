import { useEffect, type RefObject } from 'react';

/** The keys that answer what the agent asks, wherever the keyboard is: ⌃1 to ⌃9 pick, ⌥Esc skips and, with nothing written in the box, ⌘↩ goes on. */
export function useApprovalKeys(card: RefObject<HTMLElement | null>): void {
  useEffect(() => {
    const seen = (what: string) => [...(card.current?.querySelectorAll<HTMLElement>(what) ?? [])].filter((one) => one.checkVisibility());
    const wanted = ({ key, code, ctrlKey, metaKey, altKey, shiftKey }: KeyboardEvent): HTMLElement | undefined => {
      if (shiftKey) return undefined;
      const digit = /^Digit([1-9])$/.exec(code)?.[1];
      if (digit && ctrlKey && !metaKey && !altKey) return seen('[data-key], [data-slot="questionnaire-choice"]').filter(({ dataset }) => dataset.key !== 'skip')[Number(digit) - 1];
      if (key === 'Escape' && altKey) return seen('[data-key="skip"]')[0];
      const box = document.getElementById('message') as HTMLTextAreaElement | null;
      if (key === 'Enter' && (metaKey || ctrlKey) && !box?.value) return seen('[data-slot="questionnaire-next"], [data-slot="questionnaire-submit"]')[0];
      return undefined;
    };
    const pressed = (event: KeyboardEvent) => {
      const button = document.querySelector('[role="dialog"], [role="alertdialog"]') ? undefined : wanted(event);
      if (button === undefined) return;
      event.preventDefault();
      event.stopPropagation(); // the box would take it too
      button.click();
    };
    addEventListener('keydown', pressed, true);
    return () => removeEventListener('keydown', pressed, true);
  }, [card]);
}
