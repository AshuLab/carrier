import { cn } from 'cn';
import { PlusIcon, XIcon } from '@/components/icons';
import { useId, useRef, useState, type ReactNode } from 'react';
import { Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import { InputGroup, InputGroupAddon, InputGroupButton } from '@/components/ui/input-group';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Reference } from '../../../../src/client/connection/protocol.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import { referencesIn } from '../../../../src/client/message/composing.ts';
import type { AttachedFile, Attachments } from '../../../../src/client/message/attachments.ts';
import type { Recall } from '../../core/message/recall.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { useAttach } from '../attach.ts';
import { ListeningHalo } from '../dictation/ListeningHalo.tsx';
import { AgentTags } from './AgentTags.tsx';
import { AttachedFiles } from './AttachedFiles.tsx';
import { DictationButton } from './DictationButton.tsx';
import { DraftsButton } from './DraftsButton.tsx';
import { MessageField } from './MessageField.tsx';
import { SuggestionList } from './SuggestionList.tsx';
import { useBoxDictation } from './useBoxDictation.ts';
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
  /** The messages put aside; `origin` is where this one is written. */
  drafts?: { aside: AsideMessages; box: Parameters<AsideMessages['put']>[0]; origin: string };
  dictation?: Dictation;
  /** Where a speech model is downloaded. */
  openDictation?(): void;
  /** At the right, before the microphone: what is used. */
  meter?: ReactNode;
  /** At the end: what sends it. */
  actions: ReactNode;
};

/** The box a message is written in, of a session or of a new one: what it answers to, its files, its text, and at its foot who gets it. */
export function MessageFrame({ host, box, written: { text, files, references = [], quote }, label, otherHost, noFolders, chosen, suggestions, send, escape, tools, drafts, dictation, openDictation, meter, actions }: Props) {
  const { refused, pick, paste, dropTarget: { onDragOver, onDrop } } = useAttach(box.files, otherHost, noFolders);
  const chooser = useRef<HTMLInputElement>(null);
  const field = useRef<HTMLTextAreaElement>(null);
  const heard = useBoxDictation(dictation, useId(), field, text, box.setText);
  const sendOrEnd = () => void (heard.stop() || send()); // its last words are still to come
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
        sendOrEnd();
      }}
    >
      {heard.problem && <Problem className="mb-2" title={copy.chatDictationFailed(locale)} action={<Button variant="ghost" size="xs" onClick={heard.dismiss}>{copy.dictationDismiss(locale)}</Button>}>{heard.problem}</Problem>}
      {suggestions && <SuggestionList suggestions={suggestions} />}
      <div className="relative [--corner:var(--radius-2xl)]">
        {heard.status === 'listening' && heard.levels && isOver === false && <ListeningHalo levels={heard.levels} />}
        <InputGroup className={cn('h-auto flex-col items-stretch rounded-2xl border-foreground/6! bg-foreground/4.5! has-disabled:opacity-100! dark:bg-foreground/7!', isOver ? 'ring-3 ring-ring/50' : 'ring-0!')}>
          {(quote || namesAgent || files.length > 0 || refused) && (
            <InputGroupAddon align="block-start" className="flex-col items-stretch gap-2 px-4 pt-3.5">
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
            ref={field}
            label={isOver ? copy.chatDropToAttach(locale) : label}
            text={text}
            setText={(next) => {
              heard.stop();
              box.setText(next);
            }}
            walk={box.walk}
            chosen={chosen}
            moved={suggestions?.moved}
            pasteFiles={paste}
            send={sendOrEnd}
            before={suggestions?.press}
            escape={() => void (heard.cancel() || escape?.())}
            controls={suggestions?.marked && { list: suggestions.list, option: suggestions.optionId(suggestions.marked.id) }}
          />
          <InputGroupAddon align="block-end" className="flex-wrap gap-2 px-3 pb-3">
            <input ref={chooser} type="file" multiple hidden onChange={pick} />
            <InputGroupButton size="icon-sm" aria-label={copy.chatAttachFile(locale)} title={copy.chatAttachFile(locale)} onClick={() => chooser.current!.click()}><PlusIcon /></InputGroupButton>
            {tools}
            <span className="ml-auto flex items-center gap-2">
              {drafts && <DraftsButton {...drafts} isEmpty={text.trim() === '' && files.length === 0} endsDictation={heard.stop} />}
              {meter}
              <DictationButton dictation={heard} openSettings={openDictation} />
              {actions}
            </span>
          </InputGroupAddon>
        </InputGroup>
      </div>
    </form>
  );
}
