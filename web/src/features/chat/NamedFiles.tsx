import { useEffect, useMemo, useSyncExternalStore } from 'react';
import type { FileExplorer } from '../../core/files/explorer.ts';
import type { FileLinks } from '../../core/files/links.ts';
import { fileMentions } from '../../core/files/mentions.ts';

/** With no design yet: the files of the session's folder that the agent named in a message, to open them. */
export function NamedFiles({ text, links, files }: { text: string; links: FileLinks; files: FileExplorer }) {
  const names = useMemo(() => fileMentions(text), [text]);
  const { found } = useSyncExternalStore(links.subscribe, links.state);
  useEffect(() => links.ask(names), [links, names]);
  return names.flatMap((name) => {
    const link = found[name];
    if (link === undefined || link.inside === false) return []; // the explorer only shows what is in the folder
    const { path, line, kind } = link;
    return <button key={name} onClick={() => void files.reveal(path, { line, folder: kind === 'folder' })}>{name}</button>;
  });
}
