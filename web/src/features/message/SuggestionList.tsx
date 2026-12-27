import { cn } from 'cn';
import { useEffect } from 'react';
import * as copy from '../../core/copy/copy.generated.ts';
import { Segmented } from '@/components/Segmented';
import type { SuggestionKind, Suggestions } from './useSuggestions.ts';

const locale = navigator.language;
const names: Record<SuggestionKind, string> = { skill: copy.chatSkillPlural(locale), command: copy.chatCommandPlural(locale), agent: copy.chatSuggestionsAgents(locale), session: copy.chatSuggestionsSessions(locale) };

/** Over the box, what the word at the cursor can be. The keyboard stays in the box. */
export function SuggestionList({ suggestions: { list, isOpen, tabs, tab, chooseTab, shown, marked, optionId } }: { suggestions: Suggestions }) {
  const option = marked && optionId(marked.id);
  useEffect(() => void (option && document.getElementById(option)?.scrollIntoView({ block: 'nearest' })), [option]);
  if (isOpen === false) return null;
  return (
    <div className="absolute inset-x-0 bottom-full z-20 mb-2 rounded-lg border bg-popover text-sm text-popover-foreground shadow-md" onMouseDown={(event) => event.preventDefault() /* the box keeps the keyboard */}>
      <div className="p-1"><Segmented label={copy.chatSuggestions(locale)} value={tab ?? 'all'} choices={[{ value: 'all' as const, words: copy.chatSuggestionsAll(locale) }, ...tabs.map((one) => ({ value: one, words: names[one] }))]} choose={(next) => chooseTab(next === 'all' ? undefined : next)} /></div>
      {shown.length === 0 && <p role="status" className="px-3 py-2 text-muted-foreground">{tabs.includes('skill') ? copy.chatSuggestionsNoCommand(locale) : copy.chatSuggestionsNoReference(locale)}</p>}
      <ul id={list} role="listbox" aria-label={copy.chatSuggestions(locale)} className="max-h-72 overflow-y-auto p-1">
        {shown.map(({ id, words, detail, take }) => (
          <li
            key={id}
            id={optionId(id)}
            role="option"
            aria-selected={id === marked?.id}
            className={cn('flex cursor-default gap-3 rounded-md px-2 py-1.5 hover:bg-accent/50', id === marked?.id && 'bg-accent text-accent-foreground')}
            onMouseDown={take}
          >
            <span className="shrink-0 font-medium">{words}</span><span className="truncate text-muted-foreground">{detail}</span>
          </li>
        ))}
      </ul>
      <p className="border-t px-3 py-1.5 text-xs text-muted-foreground">{[...(shown.length > 0 ? [copy.chatSuggestionsKeyTake(locale, { keys: '⇥ ↵' }), copy.chatSuggestionsKeyMove(locale)] : []), copy.chatSuggestionsKeyTab(locale, { keys: '⇧⇥' }), copy.chatSuggestionsKeyClose(locale)].join(' · ')}</p>
    </div>
  );
}
