import type { HostConnection } from '../../../../src/client/host/host.ts';
import { withPaths } from '../../../../src/client/message/attachments.ts';

/** A file of a message that was sent. `kept` says where the host has it, which is under the session it was first sent in: a fork names the files of the other. */
export type SentFile = { path: string; name: string; folder: boolean; kept?: { sessionId: string; attachment: string } };

/** A message as the person sent it, with the command it invoked. */
export const sentAs = ({ command, text }: { command?: string; text: string }) => (command ? `/${command} ${text}`.trim() : text);

/** A sent message in its words and its files. */
export function sentMessage(message: string): { text: string; files: SentFile[] } {
  const { text, paths } = withPaths(message) ?? { text: message, paths: [] };
  const files = paths.map((path): SentFile => {
    const [, sessionId, attachment] = /\/sessions\/data\/([\w-]+)\/attachments\/([\w-]+)\/[^/]+$/.exec(path) ?? [];
    return { path, name: path.split('/').filter(Boolean).at(-1) ?? path, folder: path.endsWith('/'), ...(sessionId && attachment && { kept: { sessionId, attachment } }) };
  });
  return { text, files };
}

/** What a sent file has, as the file explorer reads one. `secret` asks for a file that looks like one. */
export const readSent = (host: HostConnection, { sessionId, attachment }: NonNullable<SentFile['kept']>, name: string, secret = false) =>
  host.ask('sessionFile', { sessionId, attachment, path: name, ...(secret && { secret }) });
