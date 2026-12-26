import { useEffect, useMemo, useSyncExternalStore } from 'react';
import type { FileExplorer } from '../../core/files/explorer.ts';
import type { FileLinks } from '../../core/files/links.ts';
import { fileMentions } from '../../core/files/mentions.ts';

type Props = { text: string; links: FileLinks; files: FileExplorer; /** Shows a file of this machine in its folder; absent for a session of another. */ showFile?(path: string): void };

/** With no design yet: the files that the agent named in a message, to open them; one outside the session's folder is only shown where it is. */
export function NamedFiles({ text, links, files, showFile }: Props) {
  const names = useMemo(() => fileMentions(text), [text]);
  const { found } = useSyncExternalStore(links.subscribe, links.state);
  useEffect(() => links.ask(names), [links, names]);
  return names.flatMap((name) => {
    const link = found[name];
    if (link === undefined || (link.inside === false && showFile === undefined)) return [];
    const { path, line, kind } = link;
    if (link.inside === false) return <button key={name} onClick={() => showFile!(path)}>{name} (show in its folder)</button>;
    return <button key={name} onClick={() => void files.reveal(path, { line, folder: kind === 'folder' })}>{name}</button>;
  });
}
