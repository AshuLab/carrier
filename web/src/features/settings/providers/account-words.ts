import installs from '../../../../../apple/Sources/CarrierCore/Resources/agent-installs.json';
import { accountHarnessNames, configDirVariable, harnessLabel, plainAcpAgents, type AccountHarness } from '../../../../../src/harnesses/names.ts';
import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
export type Account = SessionsReplies['providers']['accounts'][number];
export type Harness = Account['harness'];
const variables: Partial<Record<Harness, string>> = configDirVariable;
/** Every agent the service knows. `variable` is what the folder of its sign-in is called in its environment; most have none. */
export const harnesses = Object.fromEntries(accountHarnessNames.map((id) => [id, { name: harnessLabel[id], variable: variables[id] }])) as Record<Harness, { name: string; variable?: string }>;
/** How its maker says it is installed. Carrier shows it and never runs it. */
export const installOf = (harness: Harness): { command?: string; page: string } | undefined => (installs as Partial<Record<Harness, { command?: string; page: string }>>)[harness];
const loginOf = (harness: AccountHarness): string | undefined => (harness in plainAcpAgents ? (plainAcpAgents as Record<string, { login?: string }>)[harness]!.login : undefined);
/** Whether Carrier knows how it is updated; the ones known only by their command are listed when they are on the machine. */
export const knowsUpdate = (harness: Harness) => harness in plainAcpAgents === false;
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
  if (what === 'update') return `${program} ${harness === 'opencode' || harness === 'kilo' ? 'upgrade' : 'update'}`;
  const { variable } = harnesses[harness];
  const own: Partial<Record<Harness, string>> = { claude: 'auth login', codex: 'login', copilot: 'login', opencode: 'auth login', kilo: 'auth login', goose: 'configure' };
  // an adapter (`pi-acp`) signs in through the program it runs, so the account's own `command` is not that one
  const [first = harness, ...rest] = (loginOf(harness) ?? [harness, own[harness]].filter(Boolean).join(' ')).split(' ');
  const line = [first === harness ? program : first, ...rest].join(' ');
  return configDir && variable ? `${variable}=${quoted(configDir)} ${line}` : line;
}
