import type { NewSessionStore } from './new-session.ts';

/** Goes on with the new session that is being written on another host. Where it works and its agent are that host's to choose; its files are sent there again. */
export async function moveNewSession(from: NewSessionStore, to: NewSessionStore): Promise<void> {
  const { text, quote } = from.state();
  const files = from.files.sources();
  to.setText(text);
  to.setQuote(quote);
  to.files.attach(files);
  await from.discard();
}
