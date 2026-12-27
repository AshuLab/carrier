import { useId } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { CopyLine } from '@/components/CopyLine';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../core/copy/copy.generated.ts';
import { roleEfforts } from '../../../core/settings/roles.ts';
import { accountUsage, type Quota } from '../../../core/usage/quotas.ts';
import { useProblem } from '../fleet/FleetSettings.tsx';
import { useRoleModels } from '../fleet/role-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { accountName, harnesses, stateWords, usesWords, type Account } from './account-words.ts';
import { UsageMeters } from './UsageMeters.tsx';

const locale = navigator.language;
const icons = ['bolt', 'star', 'briefcase', 'person', 'people', 'code', 'flask', 'leaf', 'moon', 'heart', 'cube', 'letter', 'flame', 'sparkles', 'paperplane', 'globe', 'shield', 'key', 'house', 'book', 'hammer', 'cloud', 'bell'] as const;
const colors = ['red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink', 'mint', 'cyan', 'indigo', 'brown', 'gray'] as const;
/** What the person types to sign the account in, in its own folder. */
const signIn = ({ harness, configDir }: Account) => {
  const line = { claude: 'claude auth login', codex: 'codex login', agy: 'agy' }[harness];
  const { variable } = harnesses[harness];
  return configDir && variable ? `${variable}=${/^[\w./~-]+$/.test(configDir) ? configDir : `'${configDir.replaceAll("'", "'\\''")}'`} ${line}` : line;
};

/** An account: how it goes, how it looks, how it runs and what it starts with. */
export function AccountScreen(props: SettingsProps & { account: Account; quotas: Quota[] }) {
  const { account, quotas, settings, open, where } = props;
  const { name, harness } = account;
  const { name: tool, variable } = harnesses[harness];
  const ask = useAsk();
  const problem = useProblem(settings);
  const { models } = useRoleModels(props, name);
  const usage = accountUsage(quotas, name);
  type Changes = Parameters<typeof settings.change<'editAccount'>>[2]['changes'];
  const change = (key: keyof Changes & string, value: Changes[keyof Changes] | undefined) => void settings.change(key, 'editAccount', { name, changes: { [key]: value === undefined || value === '' ? null : value } });
  const text = (key: 'displayName' | 'label' | 'command' | 'configDir', title: string, detail: string, more: { placeholder?: string; maxLength?: number } = {}) => (
    <Row title={title} detail={detail} problem={problem(key)}><SaveField label={title} className="w-56" value={account[key] ?? ''} {...more} save={(next) => change(key, next.trim())} /></Row>
  );
  const remove = async () => {
    const said = await ask({ title: copy.providersRemoveAlert(locale, { account: accountName(account) }), detail: copy.providersRemoveMessage(locale), action: copy.providersRemove(locale), destructive: true });
    if (said !== undefined && (await settings.change('remove', 'removeAccount', { name })) !== undefined) open('providers');
  };
  const isOut = account.found && account.state === 'signedOut';
  const signInId = useId();
  return (
    <>
      <RowGroup title={accountName(account)}>
        <Row title={copy.providersAccountSubtitle(locale, { tool })} detail={usesWords(account)}><Badge variant={isOut || !account.found ? 'destructive' : 'secondary'}>{stateWords(account)}</Badge></Row>
        {isOut && <Row title={<span id={signInId}>{copy.providersSignIn(locale)}</span>} detail={copy.onboardingDetailNotSignedIn(locale)} below={<CopyLine text={signIn(account)} />} />}
        {usage && <Row title={copy.providersUsageRow(locale)}><UsageMeters usage={usage} /></Row>}
        <LinkRow title={copy.providersOpenUsage(locale)} detail={copy.providersTokensOnUsage(locale)} open={() => where.show('usage')} />
        <LinkRow title={copy.providersOpenRoles(locale)} detail={copy.providersUseInRoleDetail(locale)} open={() => open('roles')} />
        <Row title={copy.providersVersion(locale)} detail={account.path}><span className="text-xs text-muted-foreground">{account.version ?? copy.providersNotKnown(locale)}</span></Row>
      </RowGroup>
      <RowGroup title={copy.providersGroupName(locale)}>
        {text('displayName', copy.providersDisplayName(locale), copy.providersDisplayNameDetail(locale, { account: name }), { maxLength: 60, placeholder: name })}
        {text('label', copy.providersLabel(locale), copy.providersLabelDetail(locale), { maxLength: 24 })}
        <Row title={copy.providersIcon(locale)} detail={copy.providersIconDetail(locale)} problem={problem('icon')}><ChoiceSelect label={copy.providersIcon(locale)} value={account.icon ?? ''} choices={[{ value: '', words: copy.providersToolMark(locale) }, ...icons.map((which) => ({ value: which as string, words: copy.providersIconName(locale, { which }) }))]} choose={(icon) => change('icon', icon)} /></Row>
        <Row title={copy.providersColor(locale)} detail={copy.providersColorDetail(locale)} problem={problem('color')}><ChoiceSelect label={copy.providersColor(locale)} value={account.color ?? ''} choices={[{ value: '', words: copy.providersColorName(locale, { which: 'none' }) }, ...colors.map((which) => ({ value: which as string, words: copy.providersColorName(locale, { which }) }))]} choose={(color) => change('color', color)} /></Row>
      </RowGroup>
      <RowGroup title={copy.providersGroupRuns(locale)}>
        {text('command', copy.providersBinaryPath(locale), copy.providersBinaryDetail(locale, { harness: tool }), { placeholder: copy.providersBinaryPlaceholder(locale, { harness }) })}
        {variable && text('configDir', copy.providersConfigFolder(locale), copy.providersConfigFolderDetail(locale, { variable }), { placeholder: copy.providersConfigFolderPlaceholder(locale, { harness }) })}
      </RowGroup>
      <RowGroup title={copy.providersGroupDefaults(locale)}>
        <Row title={copy.providersDefaultModel(locale)} detail={copy.providersDefaultModelDetail(locale)} problem={problem('model')}><ChoiceSelect label={copy.providersDefaultModel(locale)} value={account.model ?? ''} choices={[{ value: '', words: copy.providersUseDefault(locale) }, ...models.map(({ id, label }) => ({ value: id, words: label }))]} choose={(model) => change('model', model)} /></Row>
        {harness !== 'agy' && <Row title={copy.providersDefaultEffort(locale)} detail={copy.providersDefaultEffortDetail(locale)} problem={problem('effort')}><ChoiceSelect label={copy.providersDefaultEffort(locale)} value={account.effort ?? ''} choices={[{ value: '', words: copy.providersUseDefault(locale) }, ...(models.find(({ id }) => id === account.model)?.efforts ?? roleEfforts).map((level) => ({ value: level, words: level }))]} choose={(effort) => change('effort', effort)} /></Row>}
      </RowGroup>
      <RowGroup title={copy.providersGroupAdvanced(locale)}>
        {harness !== 'agy' && <Row title={copy.providersAutoCompact(locale)} detail={copy.providersAutoCompactDetail(locale)} problem={problem('autoCompact')}><SaveField label={copy.providersAutoCompact(locale)} className="w-32 text-right" placeholder={copy.providersUseDefault(locale)} value={String(account.autoCompact ?? '')} save={(typed) => change('autoCompact', /^\d+$/.test(typed.trim()) ? Number(typed) : typed.trim())} /></Row>}
        {harness === 'claude' && <Row title={copy.providersCompactIdle(locale)} detail={copy.providersCompactIdleDetail(locale)} problem={problem('idleCompaction')}><ChoiceSelect label={copy.providersCompactIdle(locale)} value={account.idleCompaction === undefined ? '' : String(account.idleCompaction)} choices={[{ value: '', words: copy.providersIdle(locale, { which: 'useDefault' }) }, { value: 'false', words: copy.providersIdle(locale, { which: 'never' }) }, { value: 'true', words: copy.providersIdle(locale, { which: 'always' }) }]} choose={(next) => change('idleCompaction', next === '' ? undefined : next === 'true')} /></Row>}
        <Row title={copy.providersLaunchArgs(locale)} detail={copy.providersLaunchArgsDetail(locale, { harness: tool })} problem={problem('launchArgs')} below={<SaveField label={copy.providersLaunchArgs(locale)} lines={3} className="font-mono text-xs" value={(account.launchArgs ?? []).join('\n')} save={(typed) => {
          const lines = typed.split('\n').map((line) => line.trim()).filter((line) => line !== '');
          change('launchArgs', lines.length === 0 ? undefined : lines);
        }} />} />
        <Row title={copy.providersRemoveTitle(locale)} detail={copy.providersRemoveDetail(locale)} problem={problem('remove')}><Button size="sm" variant="destructive" onClick={() => void remove()}>{copy.providersRemoveButton(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
