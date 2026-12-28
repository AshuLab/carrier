import { useState } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { identityKey, identityOfProfile, type Identity } from '../../../core/settings/identities.ts';
import { keyFor, repoExtras, type FleetConfig } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';
import { RoleDraft, type NewRole } from './RoleDraft.tsx';
import { SignerAvatar } from './SignerAvatar.tsx';
import { roleHeadline } from './role-words.ts';

const locale = navigator.language;
type Reviewer = { type: string; name: string; profile?: string; provider?: string; model?: string; effort?: string };
type Reviewers = Record<string, Reviewer>;

/** The reviewers beside the first in one repository: the ones of Roles, a list of its own, which replaces them, or none. */
export function OwnReviewers(props: SettingsProps & { config: FleetConfig; repo: string }) {
  const { config, repo, settings } = props;
  const ask = useAsk();
  const problem = useProblem(settings);
  const [taken, setTaken] = useState<string>();
  const [editing, setEditing] = useState<string>();
  const now = repoExtras(config, repo);
  const plain = (all: Record<string, Reviewer> = {}): Reviewers => Object.fromEntries(Object.entries(all).map(([key, { type, name, profile, provider, model, effort }]) => [key, { type, name, ...(profile && { profile }), ...(provider && { provider }), ...(model && { model }), ...(effort && { effort }) }]));
  const everywhere = plain(config.agents.extraReviewers as Reviewers | undefined);
  const own = plain(config.repos.find(({ name }) => name === repo)?.agents?.extraReviewers as Reviewers | undefined);
  const save = async (reviewers: Reviewers | null) => (await settings.change('reviewers', 'setRepoExtraReviewers', { repo, reviewers })) !== undefined;
  const choose = async (next: string) => {
    if (next === now) return;
    if (now === 'own' && (await ask({ title: copy.watchingOwnDropAlert(locale), detail: copy.watchingOwnDropMessage(locale), action: copy.watchingOwnDropConfirm(locale), destructive: true })) === undefined) return;
    if (next === 'own' && Object.keys(everywhere).length === 0) return setEditing(''); // a list with nobody is none: it begins with its first
    await save(next === 'everywhere' ? null : next === 'none' ? {} : everywhere);
  };
  const remove = async (key: string, name: string) => {
    const said = await ask({ title: copy.watchingOwnRemoveAlert(locale, { name }), detail: Object.keys(own).length === 1 ? copy.watchingOwnRemoveLast(locale) : copy.watchingOwnRemoveDetail(locale), action: copy.watchingOwnRemoveButton(locale), destructive: true });
    if (said === undefined) return;
    const { [key]: _, ...others } = own;
    await save(others);
  };
  const profileOf = (identity: Identity) => Object.keys(config.profiles).find((name) => {
    const one = identityOfProfile(config, name);
    return one !== undefined && identityKey(one) === identityKey(identity);
  });
  const keep = async ({ name, type, identity, provider, model, effort }: NewRole) => {
    const isTaken = Object.entries(own).some(([key, one]) => key !== editing && one.name.toLowerCase() === name.toLowerCase());
    setTaken(isTaken ? copy.watchingOwnNameTaken(locale, { name }) : undefined);
    const profile = isTaken ? undefined : profileOf(identity);
    if (profile === undefined) return false;
    return save({ ...own, [editing || keyFor(name, Object.keys(own))]: { name, type, profile, provider, model, ...(effort && { effort }) } });
  };
  if (editing !== undefined) {
    const start = own[editing];
    return <RoleDraft {...props} key={editing} isNamed profiles={Object.keys(config.profiles).flatMap((name) => identityOfProfile(config, name) ?? [])} title={start?.name ?? copy.rolesNewReviewer(locale)} detail={copy.watchingMoreFooter(locale, { which: 'ownList' })} start={start && { ...start, identity: identityOfProfile(config, start.profile) }} problem={taken ?? problem('reviewers')} save={keep} close={() => (setTaken(undefined), setEditing(undefined))} />;
  }
  const shown = now === 'own' ? own : now === 'everywhere' ? everywhere : {};
  const which = ({ everywhere: 'sameAsEverywhere', own: 'ownList', none: 'noExtras' } as const)[now];
  return (
    <RowGroup title={copy.watchingGroupMore(locale)} note={copy.watchingMoreFooter(locale, { which })} action={now === 'own' && <Button size="sm" variant="secondary" disabled={Object.keys(own).length >= 3} onClick={() => setEditing('')}>{copy.rolesParallelAdd(locale)}</Button>}>
      <Row title={copy.watchingMoreChoiceTitle(locale)} detail={copy.watchingMoreChoiceDetail(locale)} problem={problem('reviewers')}>
        <ChoiceSelect label={copy.watchingMoreChoiceTitle(locale)} value={now} choices={[{ value: 'everywhere', words: copy.projectsSameAsEverywhere(locale) }, { value: 'own', words: copy.watchingOwnList(locale) }, { value: 'none', words: copy.watchingNone(locale) }]} choose={(next) => void choose(next)} />
      </Row>
      {Object.entries(shown).map(([key, reviewer]) => (
        <Row key={key} avatar={<SignerAvatar identity={identityOfProfile(config, reviewer.profile)} />} title={reviewer.name} detail={`${copy.rolesExtraType(locale, { type: reviewer.type })} · ${roleHeadline(reviewer)}`}>
          {now === 'own' ? <><Button size="sm" variant="secondary" onClick={() => setEditing(key)}>{copy.providersChange(locale)}</Button><Button size="sm" variant="destructive" onClick={() => void remove(key, reviewer.name)}>{copy.watchingOwnRemoveButton(locale)}</Button></> : <span className="text-xs text-muted-foreground">{copy.watchingMoreFromRoles(locale)}</span>}
        </Row>
      ))}
      {Object.keys(shown).length === 0 && <Row title={now === 'none' ? copy.watchingMoreOnlyReviewer(locale) : now === 'own' ? copy.watchingOwnEmpty(locale) : copy.watchingMoreNoneInRoles(locale)} />}
    </RowGroup>
  );
}
