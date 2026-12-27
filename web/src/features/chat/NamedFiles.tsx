import { useEffect, useMemo, useSyncExternalStore, type MouseEvent } from 'react';
import type { FileExplorer } from '../../core/files/explorer.ts';
import { linkAction, type FileLink, type FileLinks, type LinkAction } from '../../core/files/links.ts';
import { fileMentions } from '../../core/files/mentions.ts';

type Props = {
  text: string;
  links: FileLinks;
  files: FileExplorer;
  /** The session's, when its files are on this machine. */
  folder?: string;
  openHere(action: Extract<LinkAction, { do: 'open' | 'show' }>): void;
};

/** With no design yet: the files that the agent named in a message, to open them. */
export function NamedFiles({ text, links, files, folder, openHere }: Props) {
  const names = useMemo(() => fileMentions(text), [text]);
  const { found } = useSyncExternalStore(links.subscribe, links.state);
  useEffect(() => links.ask(names), [links, names]);
  const click = (link: FileLink, { metaKey, ctrlKey, altKey }: MouseEvent) => {
    const action = linkAction(link, folder, { mod: metaKey || ctrlKey, alt: altKey });
    if (action?.do === 'reveal') void files.reveal(action.path, { line: action.line, folder: action.isFolder });
    else if (action) openHere(action);
  };
  return names.flatMap((name) => {
    const link = found[name];
    return link && linkAction(link, folder) ? [<button key={name} onClick={(event) => click(link, event)}>{name}</button>] : [];
  });
}
