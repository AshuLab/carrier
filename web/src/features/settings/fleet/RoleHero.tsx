import { useContext } from 'react';
import { Badge } from '@/components/ui/badge';
import { Card } from '@/components/ui/card';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { FleetConfig, RoleRow } from '../../../core/settings/roles.ts';
import { identityKey, identityOfProfile } from '../../../core/settings/identities.ts';
import { RoleStrip } from './EpicRail.tsx';
import { roleHeadline } from './role-words.ts';
import { SignerAvatar } from './SignerAvatar.tsx';
import { SignerPictures } from './signer-pictures.ts';

const locale = navigator.language;

type Props = { config: FleetConfig; rows: RoleRow[]; row: RoleRow; account?: Parameters<typeof SignerAvatar>[0]['account']; /** Its login, for the one of this machine. */ login?: string; /** What an extra reviewer looks at. */ type?: string; open(key: string): void };

/** Who works in a role, and the way to the others of an epic. */
export function RoleHero({ config, rows, row, account, login, type, open }: Props) {
  const { profile } = row.value;
  const identity = identityOfProfile(config, profile);
  const pictures = useContext(SignerPictures);
  const name = identity?.kind === 'forge' ? identity.agent : identity ? login ?? copy.rolesIdentityGh(locale) : profile ?? copy.rolesNoIdentityYet(locale);
  const source = identity === undefined ? undefined : identity.kind === 'gh' ? copy.rolesOwnAccount(locale) : pictures.has(identityKey(identity)) ? copy.rolesPicture(locale) : copy.rolesInitials(locale);
  return (
    <Card className="gap-3 bg-foreground/5! p-4 ring-0">
      <div className="flex items-center gap-4">
        <SignerAvatar isLarge identity={identity} account={account} />
        <div className="flex min-w-0 flex-col gap-0.5">
          <h2 className="truncate text-base font-semibold">{name}</h2>
          <p className="truncate text-xs text-muted-foreground">{roleHeadline(row.value)}</p>
          <span className="mt-1 flex flex-wrap gap-1.5">
            {source ? <Badge variant="secondary">{source}</Badge> : profile && <Badge variant="warning">{copy.rolesNotInForge(locale)}</Badge>}
            {type && <Badge variant="secondary">{copy.rolesExtraType(locale, { type })}</Badge>}
          </span>
        </div>
      </div>
      <Separator />
      <RoleStrip config={config} rows={rows} current={row.key} open={open} />
    </Card>
  );
}
