import { useState } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { CopyLine } from '@/components/CopyLine';
import { Row, RowGroup } from '@/components/Rows';
import { SearchField } from '@/components/SearchField';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Agent } from '../../core/onboarding/agents.ts';
import { harnesses, installOf } from '../settings/providers/account-words.ts';
import { InstallPage } from '../settings/providers/InstallGroup.tsx';

const locale = navigator.language;
/** As many as show when there is nothing else to see. */
const FIRST = 5;

function OtherRow({ harness }: Agent) {
  const [isOpen, setOpen] = useState(false);
  const { name } = harnesses[harness];
  const install = installOf(harness);
  const lines = isOpen && install && (
    <div className="flex flex-col items-start gap-2">
      {install.command && <CopyLine label={name} text={install.command} />}
      <InstallPage page={install.page}>{new URL(install.page).host}</InstallPage>
    </div>
  );
  return (
    <Row icon={<AccountMark account={{ name: harness, harness }} className="size-4.5!" />} title={name} below={lines}>
      {isOpen === false && <Button type="button" size="sm" variant="secondary" aria-label={`${copy.providersInstallTitle(locale)}: ${name}`} onClick={() => setOpen(true)}>{copy.providersInstallTitle(locale)}</Button>}
    </Row>
  );
}

/** The agents that are not on this machine, each with how its maker says it is installed. Carrier installs none. */
export function OtherAgents({ agents, isOnly }: { agents: Agent[]; /** There is no agent here yet, so the first ones show. */ isOnly: boolean }) {
  const [isWhole, setWhole] = useState(false);
  const [query, setQuery] = useState('');
  const words = query.trim().toLocaleLowerCase(locale);
  const shown = isWhole ? agents.filter(({ harness }) => harnesses[harness].name.toLocaleLowerCase(locale).includes(words)) : agents.slice(0, isOnly ? FIRST : 0);
  return (
    <div className="flex flex-col gap-2">
      {isWhole && <SearchField label={copy.onboardingAgentsFind(locale)} query={query} setQuery={setQuery} onKeyDown={(event) => event.key === 'Enter' && event.preventDefault()} />}
      {shown.length > 0 && <RowGroup title={copy.onboardingAgentsOthers(locale)} note={copy.providersInstallFooter(locale)} className={isWhole ? 'max-h-72 overflow-y-auto *:shrink-0' : undefined}>{shown.map((agent) => <OtherRow key={agent.harness} {...agent} />)}</RowGroup>}
      {isWhole && shown.length === 0 && <p className="text-center text-sm text-muted-foreground">{copy.providersNothingMatches(locale, { filter: query })}</p>}
      <Button type="button" variant="ghost" size="sm" className="self-start" aria-expanded={isWhole} onClick={() => {
        setWhole(isWhole === false);
        setQuery('');
      }}>{isWhole ? copy.pieceFoldShowLess(locale) : copy.onboardingAgentsMore(locale, { count: agents.length - shown.length })}</Button>
    </div>
  );
}
