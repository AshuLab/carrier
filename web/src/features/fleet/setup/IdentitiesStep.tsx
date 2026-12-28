import { BotIcon, UserIcon } from '@/components/icons';
import { useState } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { CopyLine } from '@/components/CopyLine';
import { InfoTip } from '@/components/InfoTip';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { canOnlyComment } from '../../../core/fleet/setup/draft.ts';
import { identitiesOf, isSameIdentity } from '../../../core/fleet/setup/facts.ts';
import type { Identity } from '../../../core/settings/identities.ts';
import type { StepProps } from './FleetSetupPage.tsx';
import { LeadRow } from './LeadRow.tsx';
import { rolesOf, roleWords, signerChoice, signerName } from './setup-words.ts';

const locale = navigator.language;
const mine: Identity = { kind: 'gh' };
const GUIDE = 'https://github.com/AshuLab/agent-forge/blob/main/docs/github-app.md';

/** Who each role signs as and, with no bot, how to make one. */
export function IdentitiesStep(props: StepProps) {
  const { facts, draft, setup } = props;
  const [asksHow, setAsksHow] = useState<boolean>();
  const bots = facts.forge.agents;
  const offered = identitiesOf(facts);
  const usedBy = (identity: Identity) => rolesOf(draft).filter((role) => isSameIdentity(draft.identities[role], identity)).map((role) => roleWords[role].title).join(', ') || copy.identitiesNoRole(locale);
  const goOnAsMe = () => {
    setAsksHow(false);
    setup.change({ identities: { author: mine, reviewer: mine, lead: mine } });
  };
  const comments = canOnlyComment(draft);
  return (
    <>
      <RowGroup title={copy.fleetSetupIdsAvailable(locale)} action={<InfoTip>{copy.fleetTipFound(locale)}</InfoTip>}>
        <Row icon={<UserIcon />} title={signerChoice(mine, facts)} detail={facts.login === undefined ? copy.fleetSetupIdsNotFound(locale) : copy.rolesIdentityGh(locale)}><Used>{usedBy(mine)}</Used></Row>
        {bots.map(({ name, appId }) => <Row key={name} icon={<BotIcon />} title={name} detail={appId != null && copy.identitiesAppId(locale, { id: String(appId) })}><Used>{usedBy({ kind: 'forge', agent: name })}</Used></Row>)}
      </RowGroup>
      {(asksHow ?? bots.length === 0) ? <HowToMakeOne {...props} goOnAsMe={goOnAsMe} /> : (
        <RowGroup
          action={bots.length < 2 && <Button type="button" variant="link" size="sm" onClick={() => setAsksHow(true)}>{bots.length === 0 ? copy.fleetSetupCreateBotLink(locale) : copy.fleetSetupCreateAnotherBotLink(locale)}</Button>}
          note={comments.length > 0 && (
            <>
              {comments.includes('reviewer') && <span className="block">{copy.rolesSharedSame(locale, { profile: signerName(draft.identities.author, facts) })}<InfoTip>{copy.fleetTipSame(locale)}</InfoTip></span>}
              {comments.includes('lead') && <span className="block">{copy.fleetSetupLeadAsAuthor(locale)}<InfoTip>{copy.fleetTipLeadid(locale)}</InfoTip></span>}
            </>
          )}
        >
          {rolesOf(draft).map((role) => (
            <Row key={role} {...roleWords[role]}>
              <ChoiceSelect label={roleWords[role].title} value={signerName(draft.identities[role], facts)} choices={offered.map((identity) => ({ value: signerName(identity, facts), words: signerChoice(identity, facts) }))} choose={(name) => setup.change({ identities: { ...draft.identities, [role]: offered.find((identity) => signerName(identity, facts) === name)! } })} />
            </Row>
          ))}
          <LeadRow draft={draft} setup={setup} />
        </RowGroup>
      )}
    </>
  );
}

const Used = ({ children }: { children: string }) => <span className="text-xs text-muted-foreground">{children}</span>;

/** The four things to do in order, with what can be told of each from here. */
function HowToMakeOne({ facts: { forge }, checkAgain, goOnAsMe }: StepProps & { goOnAsMe(): void }) {
  const number = (at: number) => <span className="text-xs font-semibold text-muted-foreground">{at}</span>;
  return (
    <RowGroup
      title={copy.fleetSetupBotsCardTitle(locale)} action={<InfoTip>{copy.fleetTipCreatebots(locale)}</InfoTip>}
      note={<>{copy.fleetSetupBotsCardHint(locale)}<InfoTip>{copy.fleetTipWhysep(locale)}</InfoTip> <Button type="button" variant="link" size="sm" className="h-auto p-0 text-xs" onClick={goOnAsMe}>{copy.fleetSetupBotsCardEscape(locale)}</Button></>}
    >
      <Row icon={number(1)} title={copy.fleetSetupBotsCardAgentForge(locale)} below={forge.installed ? undefined : <CopyLine text="pnpm add -g @ashulab/agent-forge" />}>
        <Badge variant={forge.installed ? 'success' : 'secondary'}>{forge.installed ? copy.fleetSetupBotsCardInstalled(locale) : copy.fleetSetupBotsCardNotInstalled(locale)}</Badge>
      </Row>
      <Row icon={number(2)} title={copy.fleetSetupBotsCardCreate(locale)} below={forge.installed && <CopyLine text="agent-forge add" />}><Used>{copy.fleetSetupBotsCardFound(locale, { count: forge.agents.length })}</Used></Row>
      <Row icon={number(3)} title={<>{copy.fleetSetupBotsCardInstall(locale)}<InfoTip>{copy.fleetTipOwner(locale)}</InfoTip></>}>
        <Button size="sm" variant="outline" nativeButton={false} render={<a href={GUIDE} target="_blank" rel="noreferrer noopener" />}>{copy.fleetSetupBotsCardGuide(locale)}</Button>
      </Row>
      <Row icon={number(4)} title={copy.fleetSetupBotsCardRefresh(locale)}>{checkAgain}</Row>
    </RowGroup>
  );
}
