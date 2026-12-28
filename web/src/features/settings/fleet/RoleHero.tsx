import { Card } from '@/components/ui/card';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { FleetConfig, RoleRow } from '../../../core/settings/roles.ts';
import { identityOfProfile } from '../../../core/settings/identities.ts';
import { RoleStrip } from './EpicRail.tsx';
import { roleHeadline } from './role-words.ts';
import { SignerAvatar } from './SignerAvatar.tsx';

type Props = { config: FleetConfig; rows: RoleRow[]; row: RoleRow; account?: Parameters<typeof SignerAvatar>[0]['account']; /** Its login, for the one of this machine. */ login?: string; open(key: string): void };

/** Who works in a role, and the way to the others of an epic. */
export function RoleHero({ config, rows, row, account, login, open }: Props) {
  const identity = identityOfProfile(config, row.value.profile);
  return (
    <Card className="gap-3 bg-foreground/5! p-4 ring-0">
      <div className="flex items-center gap-4">
        <SignerAvatar isLarge identity={identity} account={account} />
        <div className="flex min-w-0 flex-col gap-0.5"><h2 className="truncate text-base font-semibold">{identity?.kind === 'forge' ? identity.agent : identity ? login ?? copy.rolesIdentityGh(navigator.language) : copy.rolesNoIdentity(navigator.language)}</h2><p className="truncate text-xs text-muted-foreground">{[roleHeadline(row.value), row.value.profile].filter(Boolean).join(' · ')}</p></div>
      </div>
      <Separator />
      <RoleStrip config={config} rows={rows} current={row.key} open={open} />
    </Card>
  );
}
