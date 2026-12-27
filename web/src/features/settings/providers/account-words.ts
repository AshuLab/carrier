import type { SessionsReplies } from '../../../connection/protocol.ts';
import * as copy from '../../../core/copy/copy.generated.ts';

const locale = navigator.language;
export type Account = SessionsReplies['providers']['accounts'][number];
export type Harness = Account['harness'];
/** `variable` is what the folder of its sign-in is called in its environment; Antigravity has none. */
export const harnesses: Record<Harness, { name: string; variable?: string }> = {
  claude: { name: 'Claude Code', variable: 'CLAUDE_CONFIG_DIR' }, codex: { name: 'Codex', variable: 'CODEX_HOME' }, agy: { name: 'Antigravity' },
};
export const accountName = ({ name, displayName }: Pick<Account, 'name' | 'displayName'>) => displayName ?? name;
export const stateWords = ({ found, state = 'unknown' }: Account) => copy.providersStatus(locale, { which: found ? state : 'missing' });
/** What Fleet and the chat use it for. */
export const usesWords = ({ uses = [] }: Account) => (uses.length === 0 ? copy.providersNotUsed(locale) : copy.providersUsedBy(locale, { uses: new Intl.ListFormat(locale).format(uses.map(String)) }));
