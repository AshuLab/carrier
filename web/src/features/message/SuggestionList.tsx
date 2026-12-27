import { cn } from 'cn';
import { useEffect } from 'react';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Suggestions } from './useSuggestions.ts';

/** Over the box, what the word at the cursor can be. The keyboard stays in the box. */
export function SuggestionList({ suggestions: { list, shown, marked, optionId } }: { suggestions: Suggestions }) {
  const option = marked && optionId(marked.id);
  useEffect(() => void (option && document.getElementById(option)?.scrollIntoView({ block: 'nearest' })), [option]);
  if (shown.length === 0) return null;
  return (
    <ul id={list} role="listbox" aria-label={copy.chatSuggestions(navigator.language)} className="absolute inset-x-0 bottom-full z-20 mb-2 max-h-72 overflow-y-auto rounded-lg border bg-popover p-1 text-sm text-popover-foreground shadow-md">
      {shown.map(({ id, words, detail, take }) => (
        <li
          key={id}
          id={optionId(id)}
          role="option"
          aria-selected={id === marked?.id}
          className={cn('flex cursor-default gap-3 rounded-md px-2 py-1.5 hover:bg-accent/50', id === marked?.id && 'bg-accent text-accent-foreground')}
          onMouseDown={(event) => {
            event.preventDefault(); // the box keeps the keyboard
            take();
          }}
        >
          <span className="shrink-0 font-medium">{words}</span><span className="truncate text-muted-foreground">{detail}</span>
        </li>
      ))}
    </ul>
  );
}
