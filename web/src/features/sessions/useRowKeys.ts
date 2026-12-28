import { useEffect, useRef, type KeyboardEvent } from 'react';

/** ↑ and ↓ go from row to row of a list, also from its search; Enter opens the one they are on, which is a button. `takes`: the list has the keyboard from the start. */
export function useRowKeys(takes: boolean) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => void (takes && ref.current?.focus()), [takes]);
  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    const { key, target, currentTarget: list } = event;
    const by = { ArrowDown: 1, ArrowUp: -1 }[key];
    const isOnRow = target instanceof HTMLElement && (target === list || target.matches('[data-row], [type=search]')); // a menu of a row has its own arrows
    if (by === undefined || isOnRow === false || event.metaKey || event.ctrlKey || event.altKey || event.shiftKey) return;
    const rows = [...list.querySelectorAll<HTMLElement>('[data-row]')];
    const at = rows.indexOf(target);
    const next = at < 0 ? (by > 0 ? 0 : rows.length - 1) : Math.min(Math.max(at + by, 0), rows.length - 1);
    event.preventDefault();
    rows[next]?.focus();
  };
  return { ref, tabIndex: -1, onKeyDown };
}
