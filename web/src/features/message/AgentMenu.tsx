import { useRef, useState, type ReactNode } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { ChevronDownIcon, SearchIcon } from '@/components/icons';
import { PickLine } from '@/components/PickLine';
import { Segmented } from '@/components/Segmented';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { Separator } from '@/components/ui/separator';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import type { ChatOption } from '../../connection/protocol.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { CatalogState } from '../../core/host/catalog.ts';
import { agentMenu, currentOf, riskOf } from '../../core/message/agent-menu.ts';
import { detailOf, labelOf, shortOf } from './option-words.ts';
import { OptionPick } from './OptionPick.tsx';

const locale = navigator.language;
/** With more models than this they are searched. */
const MANY = 5;
const tones = { low: 'success', medium: 'warning', high: 'destructive' } as const;
type Props = { offers: CatalogState['offers']; agent?: string; chooseAgent(name: string): void; options: ChatOption[]; chooseOption(id: string, value: string): void; /** Why there are no options. */ note?: string; /** Its reasoning changes between turns, and one is open. */ isBusy?: boolean };

/** Who gets the message, in one button: the account, its model, how much it thinks and what it may do. */
export function AgentMenu({ offers, agent, chooseAgent, options, chooseOption, note, isBusy }: Props) {
  const accounts = (offers?.agents ?? []).map(({ name, account, harness, found }) => {
    const { label, icon, color } = offers?.accounts.find((one) => one.name === account) ?? {};
    return { name, found, label, mark: { name, harness, label, icon, color } };
  });
  const shown = accounts.find(({ name }) => name === agent);
  const { model, reasoning, access, others, freer } = agentMenu(options);
  const modelName = model && currentOf(model)?.label.replace(' (recommended)', '');
  const level = reasoning && currentOf(reasoning);
  const words = [shown?.label, modelName ?? agent, level && labelOf('effort', level), freer && labelOf(freer.option, freer.value)].filter((one) => one !== undefined);
  const [first, ...rest] = words;
  return (
    <Popover>
      <PopoverTrigger render={<InputGroupButton size="sm" className="h-8.5 max-w-full min-w-0 shrink gap-2 bg-foreground/8 px-3 hover:bg-foreground/12 aria-expanded:bg-foreground/12" />} aria-label={`${copy.chatComposerHelp(locale)}: ${words.join(', ')}`} title={copy.chatComposerHelp(locale)}>
        {shown && <AccountMark account={shown.mark} />}<span className="truncate text-foreground">{first}{rest.map((word) => <span key={word} className="font-normal text-muted-foreground"> · {word}</span>)}</span><ChevronDownIcon className="size-3" />
      </PopoverTrigger>
      <PopoverContent align="start" aria-label={copy.chatComposerHelp(locale)} className="w-[min(28rem,calc(100vw-2rem))] gap-0 p-0">
        <Tabs value={agent ?? ''} onValueChange={(next) => next !== agent && chooseAgent(next)} className="gap-0">
          <TabsList variant="line" className="w-full justify-start overflow-x-auto px-2 pt-1 group-data-horizontal/tabs:h-10">
            {accounts.map(({ name, found, label, mark }) => <TabsTrigger key={name} value={name} disabled={found === false} title={found ? name : copy.chatPickerNotSignedIn(locale, { account: label ?? name })} className="flex-none px-2 after:bottom-0!"><AccountMark account={mark} />{label ?? name}</TabsTrigger>)}
          </TabsList>
          <Separator />
          <TabsContent value={agent ?? ''}>
            {model ? <Models key={agent} option={model} choose={(value) => chooseOption('model', value)} /> : <p role="status" className="p-6 text-center text-xs text-muted-foreground">{note ?? copy.chatComposerEmptyNote(locale)}</p>}
            {model && <Separator />}
            {(reasoning || model) && (
              <Choice title={copy.chatComposerReasoning(locale)} note={reasoning === undefined ? copy.chatComposerNoLevels(locale) : isBusy ? copy.chatComposerBusyNote(locale) : undefined}>
                {reasoning && <Segmented isWide label={copy.chatComposerReasoning(locale)} disabled={isBusy} value={reasoning.current} choices={segments(reasoning)} choose={(value) => chooseOption('effort', value)} />}
              </Choice>
            )}
            {access.map((option) => {
              const [title, current] = [option.id === 'permissionMode' ? copy.chatComposerAccess(locale) : option.label, currentOf(option)];
              return (
                <Choice key={option.id} title={title} note={current && (detailOf(option.id, current) ?? current.label)}>
                  <Segmented isWide label={title} tone={current && tones[riskOf(option.values.indexOf(current), option.values.length)]} value={option.current} choices={segments(option)} choose={(value) => chooseOption(option.id, value)} />
                </Choice>
              );
            })}
            {others.map((option) => <div key={option.id} className="flex items-center justify-between px-3 py-1 text-xs font-medium">{option.label}<OptionPick option={option} choose={(value) => chooseOption(option.id, value)} /></div>)}
          </TabsContent>
        </Tabs>
      </PopoverContent>
    </Popover>
  );
}

const segments = ({ id, values }: ChatOption) => values.map((one) => ({ value: one.id, words: shortOf(id, one) }));

const Choice = ({ title, note, children }: { title: string; note?: string; children: ReactNode }) => (
  <div className="flex flex-col gap-1.5 px-3 py-2">
    <span className="text-xs font-medium text-muted-foreground">{title}</span>
    {children}
    {note && <p className="text-xs text-muted-foreground">{note}</p>}
  </div>
);

function Models({ option: { values, current }, choose }: { option: ChatOption; choose(value: string): void }) {
  const [query, setQuery] = useState('');
  const wasShown = useRef(false);
  const shown = values.filter(({ label }) => label.toLowerCase().includes(query.trim().toLowerCase()));
  const show = (line: HTMLDivElement | null) => {
    if (line === null || wasShown.current) return;
    wasShown.current = true;
    line.scrollIntoView({ block: 'nearest' });
  };
  return (
    <>
      {values.length > MANY && <InputGroup className="m-2 mb-0 w-auto"><InputGroupAddon><SearchIcon /></InputGroupAddon><InputGroupInput type="search" aria-label={copy.chatPickerSearch(locale)} placeholder={copy.chatPickerSearch(locale)} value={query} onChange={({ target }) => setQuery(target.value)} /></InputGroup>}
      <div role="group" aria-label={copy.chatPeekModel(locale)} className="flex max-h-52 min-h-24 flex-col gap-0.5 overflow-y-auto p-1.5">
        {shown.map(({ id, label, version, detail }) => <div key={id} ref={id === current ? show : undefined} className="flex shrink-0" title={detail}><PickLine chosen={id === current} words={label} detail={[version, detail].filter(Boolean).join(' · ') || undefined} pick={() => choose(id)} /></div>)}
        {shown.length === 0 && <p role="status" className="p-2 text-xs text-muted-foreground">{copy.chatComposerNoMatch(locale)}</p>}
      </div>
    </>
  );
}
