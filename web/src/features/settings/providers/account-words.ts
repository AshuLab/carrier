import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
export type Account = SessionsReplies['providers']['accounts'][number];
export type Harness = Account['harness'];
/** `variable` is what the folder of its sign-in is called in its environment; Antigravity has none. */
export const harnesses: Record<Harness, { name: string; variable?: string }> = {
  claude: { name: 'Claude Code', variable: 'CLAUDE_CONFIG_DIR' }, codex: { name: 'Codex', variable: 'CODEX_HOME' }, agy: { name: 'Antigravity' },
};
export const accountName = ({ name, displayName }: Pick<Account, 'name' | 'displayName'>) => displayName ?? name;
/** Where its screen is in Settings. */
export const accountPath = ({ name, harness }: Pick<Account, 'name' | 'harness'>) => `providers/${harness}/${encodeURIComponent(name)}`;
export const stateWords = ({ found, state = 'unknown' }: Account) => copy.providersStatus(locale, { which: found ? state : 'missing' });
/** What Fleet and the chat use it for. */
export const usesWords = ({ uses = [] }: Account) => (uses.length === 0 ? copy.providersNotUsed(locale) : copy.providersUsedBy(locale, { uses: new Intl.ListFormat(locale).format(uses.map(String)) }));
const quoted = (text: string) => (/^[\w./~-]+$/.test(text) ? text : `'${text.replaceAll("'", "'\\''")}'`);
/** What the person types to sign the account in, in its own folder, or to update its program. */
export function commandOf({ harness, command, configDir }: Pick<Account, 'harness' | 'command' | 'configDir'>, what: 'signIn' | 'update'): string {
  const program = quoted(command ?? harness);
  if (what === 'update') return `${program} update`;
  const { variable } = harnesses[harness];
  const line = { claude: `${program} auth login`, codex: `${program} login`, agy: program }[harness];
  return configDir && variable ? `${variable}=${quoted(configDir)} ${line}` : line;
}
