import { cn } from 'cn';
import { useEffect } from 'react';
import { Segmented } from '@/components/Segmented';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { SuggestionMark } from './SuggestionMark.tsx';
import type { Suggestion, SuggestionKind, Suggestions } from './useSuggestions.ts';

const locale = navigator.language;
const names: Record<SuggestionKind, string> = { skill: copy.chatSkillPlural(locale), command: copy.chatCommandPlural(locale), agent: copy.chatSuggestionsAgents(locale), session: copy.chatSuggestionsSessions(locale), host: copy.chatSuggestionsHosts(locale) };

/** Over the box, what the word at the cursor can be. The keyboard stays in the box. */
export function SuggestionList({ suggestions: { list, query, isOpen, tabs, tab, chooseTab, shown, marked, optionId } }: { suggestions: Suggestions }) {
  const option = marked && optionId(marked.id);
  useEffect(() => void (option && document.getElementById(option)?.scrollIntoView({ block: 'nearest' })), [option]);
  if (isOpen === false) return null;
  return (
    <div className="absolute bottom-full left-0 z-20 mb-2 w-140 max-w-full overflow-hidden rounded-xl border border-foreground/10 bg-popover text-sm text-popover-foreground shadow-lg" onMouseDown={(event) => event.preventDefault() /* the box keeps the keyboard */}>
      <div className="border-b border-foreground/8 px-2 py-1.5"><Segmented isQuiet label={copy.chatSuggestions(locale)} value={tab ?? 'all'} choices={[{ value: 'all' as const, words: copy.chatSuggestionsAll(locale) }, ...tabs.map((one) => ({ value: one, words: names[one] }))]} choose={(next) => chooseTab(next === 'all' ? undefined : next)} /></div>
      {shown.length === 0 && <p role="status" className="px-4 py-2.5 text-xs text-muted-foreground">{tabs.includes('skill') ? copy.chatSuggestionsNoCommand(locale) : tabs.includes('host') ? copy.chatSuggestionsNoReferenceOrHost(locale) : copy.chatSuggestionsNoReference(locale)}</p>}
      <ul id={list} role="listbox" aria-label={copy.chatSuggestions(locale)} className="max-h-56 overflow-y-auto px-1 not-empty:py-1">
        {shown.map((one) => (
          <li
            key={one.id}
            id={optionId(one.id)}
            role="option"
            aria-selected={one.id === marked?.id}
            aria-disabled={one.isOff}
            className={cn('flex h-8 cursor-default items-center gap-2.5 rounded-lg px-2.5 hover:bg-foreground/5', one.isOff && 'opacity-50 hover:bg-transparent', one.id === marked?.id && 'bg-foreground/10 hover:bg-foreground/10')}
            onMouseDown={one.isOff ? undefined : one.take}
          >
            <SuggestionMark suggestion={one} />
            <Name of={one} query={query} />
            {one.hint && <span className="max-w-2/5 shrink-0 truncate font-mono text-xs text-muted-foreground">{one.hint}</span>}
            <span className="min-w-0 truncate text-xs text-muted-foreground">{one.detail}</span>
          </li>
        ))}
      </ul>
      <p className="border-t border-foreground/8 px-4 py-1.5 text-[0.6875rem] text-muted-foreground">{[...(marked ? [copy.chatSuggestionsKeyTake(locale, { keys: '⇥ ↵' }), copy.chatSuggestionsKeyMove(locale)] : []), copy.chatSuggestionsKeyTab(locale, { keys: '⇧⇥' }), copy.chatSuggestionsKeyClose(locale)].join(' · ')}</p>
    </div>
  );
}

/** What was typed of it stands out. */
function Name({ of: { kind, prefix, name }, query }: { of: Suggestion; query: string }) {
  const at = query === '' ? -1 : name.toLowerCase().indexOf(query.toLowerCase());
  const isCommand = kind === 'skill' || kind === 'command';
  return (
    <span className={cn('max-w-3/5 shrink-0 truncate font-medium', isCommand && 'font-mono text-[0.8125rem]')}>
      <span className="text-muted-foreground">{prefix}</span>
      {at < 0 ? name : <>{name.slice(0, at)}<span className="font-bold text-primary">{name.slice(at, at + query.length)}</span>{name.slice(at + query.length)}</>}
    </span>
  );
}
