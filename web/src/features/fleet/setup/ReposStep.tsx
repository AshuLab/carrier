import { FolderGit2Icon } from '@/components/icons';
import { useState } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Input } from '@/components/ui/input';
import { Item } from '@/components/ui/item';
import { fold } from '../../../core/base/fold.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { StepProps } from './FleetSetupPage.tsx';

const locale = navigator.language;

/** The repositories Fleet looks at. */
export function ReposStep({ facts, draft: { repos }, setup, checkAgain, openSettings }: StepProps) {
  const [query, setQuery] = useState('');
  const shown = facts.repos.filter((repo) => fold(repo).includes(fold(query.trim())));
  if (facts.repos.length === 0) {
    return (
      <RowGroup>
        <Row icon={<FolderGit2Icon />} title={copy.fleetSetupReposEmptyTitle(locale)} detail={copy.fleetSetupReposEmptyDetail(locale)}>
          <Button type="button" variant="outline" size="sm" onClick={() => openSettings('projects')}>{copy.fleetSetupOpenProjects(locale)}</Button>{checkAgain}
        </Row>
      </RowGroup>
    );
  }
  return (
    <div className="flex flex-col gap-2">
      <Input type="search" aria-label={copy.fleetSetupReposSearch(locale)} placeholder={copy.fleetSetupReposSearch(locale)} value={query} onChange={({ target }) => setQuery(target.value)} onKeyDown={(event) => void (event.key === 'Enter' && event.preventDefault())} />
      <RowGroup className="max-h-64 overflow-y-auto" note={repos.length === 0 ? copy.fleetSetupReposNone(locale) : copy.fleetSetupReposChosen(locale, { count: repos.length })}>
        {shown.map((repo) => (
          <Item key={repo} render={<label />} className="cursor-pointer rounded-none px-4 hover:bg-muted/50">
            <Checkbox checked={repos.includes(repo)} onCheckedChange={(isOn) => setup.change({ repos: isOn ? [...repos, repo] : repos.filter((other) => other !== repo) })} />{repo}
          </Item>
        ))}
        {shown.length === 0 && <EmptyLine>{copy.emptyNoResultsFor(locale, { query })}</EmptyLine>}
      </RowGroup>
    </div>
  );
}
