import { cn } from 'cn';
import { PaperclipIcon, XIcon } from '@/components/icons';
import { useRef, useState, type ReactNode } from 'react';
import { InputGroup, InputGroupAddon, InputGroupButton } from '@/components/ui/input-group';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Reference } from '../../connection/protocol.ts';
import type { HostConnection } from '../../core/host/host.ts';
import { referencesIn } from '../../core/message/composing.ts';
import type { AttachedFile, Attachments } from '../../core/message/attachments.ts';
import type { Recall } from '../../core/message/recall.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { useAttach } from '../attach.ts';
import { AgentTags } from './AgentTags.tsx';
import { AttachedFiles } from './AttachedFiles.tsx';
import { MessageField } from './MessageField.tsx';
import { SuggestionList } from './SuggestionList.tsx';
import type { Suggestions } from './useSuggestions.ts';

const locale = navigator.language;
type Box = { files: Attachments; /** Absent where nothing was sent before. */ walk?: Recall; setText(text: string): void; setQuote?(quote: string | undefined): void; pick?(reference: Reference): void };
type Props = {
  host: HostConnection;
  box: Box;
  written: { text: string; files: AttachedFile[]; references?: Reference[]; quote?: string };
  label: string;
  otherHost?: string;
  /** Why no folder goes in it. */
  noFolders?: string;
  chosen: Preferences;
  suggestions?: Suggestions;
  send(): void;
  escape?(): void;
  /** At the left of its foot, after the button that attaches. */
  tools: ReactNode;
  /** At the right: what sends it. */
  actions: ReactNode;
};

/** The box a message is written in, of a session or of a new one: what it answers to, its files, its text, and at its foot who gets it. */
export function MessageFrame({ host, box, written: { text, files, references = [], quote }, label, otherHost, noFolders, chosen, suggestions, send, escape, tools, actions }: Props) {
  const { refused, pick, paste, dropTarget: { onDragOver, onDrop } } = useAttach(box.files, otherHost, noFolders);
  const chooser = useRef<HTMLInputElement>(null);
  const [isOver, setOver] = useState(false);
  const namesAgent = referencesIn(text, references).some(({ kind }) => kind === 'agent');
  return (
    <form
      className="relative"
      onDragOver={(event) => {
        onDragOver(event);
        setOver(event.defaultPrevented);
      }}
      onDragLeave={() => setOver(false)}
      onDrop={(event) => {
        setOver(false);
        onDrop(event);
      }}
      onSubmit={(event) => {
        event.preventDefault();
        send();
      }}
    >
      {suggestions && <SuggestionList suggestions={suggestions} />}
      <InputGroup className={cn('h-auto flex-col items-stretch rounded-xl has-disabled:bg-transparent! has-disabled:opacity-100! dark:has-disabled:bg-input/30!', isOver && 'ring-3 ring-ring/50')}>
        {(quote || namesAgent || files.length > 0 || refused) && (
          <InputGroupAddon align="block-start" className="flex-col items-stretch gap-2">
            {quote && box.setQuote && (
              <div className="flex items-start gap-2 border-l-2 pl-2">
                <p className="line-clamp-3 min-w-0 flex-1 font-normal whitespace-pre-wrap">{quote}</p>
                <InputGroupButton size="icon-xs" aria-label={copy.chatReplyDiscard(locale)} title={copy.chatReplyDiscard(locale)} onClick={() => box.setQuote!(undefined)}><XIcon /></InputGroupButton>
              </div>
            )}
            {namesAgent && box.pick && <AgentTags host={host} text={text} references={references} pick={box.pick} />}
            <AttachedFiles files={files} box={box.files} />
            {refused && <p role="alert" className="font-normal text-destructive">{refused}</p>}
          </InputGroupAddon>
        )}
        <MessageField
          label={isOver ? copy.chatDropToAttach(locale) : label}
          text={text}
          setText={box.setText}
          walk={box.walk}
          chosen={chosen}
          moved={suggestions?.moved}
          pasteFiles={paste}
          send={send}
          before={suggestions?.press}
          escape={escape}
          controls={suggestions?.marked && { list: suggestions.list, option: suggestions.optionId(suggestions.marked.id) }}
        />
        <InputGroupAddon align="block-end" className="flex-wrap gap-1">
          <input ref={chooser} type="file" multiple hidden onChange={pick} />
          <InputGroupButton size="icon-sm" aria-label={copy.chatAttachFile(locale)} title={copy.chatAttachFile(locale)} onClick={() => chooser.current!.click()}><PaperclipIcon /></InputGroupButton>
          {tools}
          <span className="ml-auto flex items-center gap-1">{actions}</span>
        </InputGroupAddon>
      </InputGroup>
    </form>
  );
}
