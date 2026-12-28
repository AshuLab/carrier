import { useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { Identity } from '../../../core/settings/identities.ts';
import type { SettingsProps } from '../settings-props.ts';
import { IdentityRow, ModelRow } from './role-rows.tsx';

const locale = navigator.language;
export type NewRole = { name: string; type: string; identity: Identity; provider: string; model: string; effort?: string };
type Props = Pick<SettingsProps, 'settings' | 'hosts'> & {
  title: string;
  detail: string;
  /** One that has a name and looks at something: a reviewer beside the first. */
  isNamed?: boolean;
  start?: Partial<NewRole>;
  /** The identities the settings already name, for one that cannot add another. */
  profiles?: Identity[];
  problem?: string;
  /** Whether it was saved. */
  save(draft: NewRole): Promise<boolean>;
  close(): void;
};

/** A role that is not there yet: it is written whole, once it has everything it needs. */
export function RoleDraft({ title, detail, isNamed = false, start = {}, profiles, problem, save, close, ...reads }: Props) {
  const [draft, setDraft] = useState<Partial<NewRole>>({ name: '', type: 'general', ...start });
  const [isSaving, setSaving] = useState(false);
  const change = (next: Partial<NewRole>) => setDraft((now) => ({ ...now, ...next }));
  const { name = '', type = '', identity, provider, model, effort } = draft;
  const missing = [...(isNamed && name.trim() === '' ? ['name' as const] : []), ...(isNamed && type.trim() === '' ? ['type' as const] : []), ...(identity ? [] : ['identity' as const]), ...(provider ? [] : ['account' as const]), ...(model ? [] : ['model' as const])];
  const send = async () => {
    setSaving(true);
    const isSaved = await save({ name: name.trim(), type: type.trim(), identity: identity!, provider: provider!, model: model!, effort });
    setSaving(false);
    if (isSaved) close();
  };
  const list = new Intl.ListFormat(locale).format(missing.map((which) => copy.rolesDraftNeeds(locale, { which })));
  return (
    <>
      <RowGroup title={title} note={missing.length > 0 ? copy.rolesDraftHint(locale, { list }) : copy.rolesNotSavedYet(locale)}>
        <p className="px-4 py-3 text-sm text-muted-foreground">{detail}</p>
        {isNamed && (
          <>
            <Row htmlFor="role-name" title={copy.rolesExtraNameTitle(locale)} detail={copy.rolesExtraNameDetail(locale)}><Input id="role-name" className="w-56" maxLength={40} value={name} onChange={({ target }) => change({ name: target.value })} /></Row>
            <Row htmlFor="role-type" title={copy.rolesExtraTypeTitle(locale)} detail={copy.rolesExtraTypeDetail(locale)}><Input id="role-type" className="w-56" maxLength={40} value={type} onChange={({ target }) => change({ type: target.value })} /></Row>
          </>
        )}
        <IdentityRow settings={reads.settings} identity={identity} only={profiles} choose={(next) => change({ identity: next })} />
        <ModelRow {...reads} title={copy.rolesModel(locale)} detail={copy.rolesModelDetail(locale)} value={{ agent: provider, model, effort }} save={(next) => change({ provider: next.agent, model: next.model, effort: next.effort })} />
      </RowGroup>
      {problem && <p role="alert" className="text-sm text-destructive">{problem}</p>}
      <div className="flex justify-end gap-2">
        <Button variant="secondary" onClick={close}>{copy.rolesRemoveCancel(locale)}</Button>
        <Button disabled={missing.length > 0 || isSaving} onClick={() => void send()}>{copy.serversSave(locale)}</Button>
      </div>
    </>
  );
}
