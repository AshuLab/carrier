import { expand } from '../projects/workspace.ts';

type Account = { name: string; harness: string; displayName?: string; configDir?: string };
const toolFolders: Record<string, string> = { claude: '~/.claude', codex: '~/.codex' };

/** The other account of the same tool that has this folder, so the same sign-in. One with no folder has the tool's own. */
export function accountWithFolder(accounts: Account[], { name, harness }: Pick<Account, 'harness'> & { name?: string }, folder: string, home: string): string | undefined {
  if (folder.trim() === '') return undefined;
  const whole = (path: string) => {
    const plain = path.trim().replace(/^\.\//, '');
    return expand(/^[/~]/.test(plain) ? plain : `~/${plain}`, home).replace(/\/+$/, '');
  };
  const found = accounts.filter((one) => one.name !== name && one.harness === harness).toSorted((a, b) => a.name.localeCompare(b.name)).find((one) => {
    const own = one.configDir || toolFolders[harness];
    return own !== undefined && whole(own) === whole(folder);
  });
  return found && (found.displayName ?? found.name);
}
