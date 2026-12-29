import { useId } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { CopyLine } from '@/components/CopyLine';
import { AccountMark } from '@/components/AccountMark';
import { MarkPicker } from '@/components/MarkPicker';
import { colorMark, iconMark, noColorMark } from '@/components/mark-choices';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { roleEfforts } from '../../../core/settings/roles.ts';
import { useProblem } from '../fleet/FleetSettings.tsx';
import { useRoleModels } from '../fleet/role-rows.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { isChatHarness } from '../../../../../src/harnesses/names.ts';
import { accountName, commandOf, harnesses, type Account } from './account-words.ts';
import { useSharedFolder } from './useSharedFolder.ts';

const locale = navigator.language;
const icons = ['bolt', 'star', 'briefcase', 'person', 'people', 'code', 'flask', 'leaf', 'moon', 'heart', 'cube', 'letter', 'flame', 'sparkles', 'paperplane', 'globe', 'shield', 'key', 'house', 'book', 'hammer', 'cloud', 'bell'] as const;
const colors = ['red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink', 'mint', 'cyan', 'indigo', 'brown', 'gray'] as const;
const compactSteps = ['100000', '200000', '400000', '600000', '800000', '1000000'];
/** An account: how it looks, how it runs and what it starts with. */
export function AccountScreen(props: SettingsProps & { account: Account }) {
  const { account, settings, open } = props;
  const { name, harness, uses = [] } = account;
  const compacts = String(account.autoCompact ?? ''); // one that is not a step stays in the list
  const { name: tool, variable } = harnesses[harness];
  const ask = useAsk();
  const problem = useProblem(settings);
  const { models } = useRoleModels(props, name);
  useScreenTitle(accountName(account), copy.providersAccountSubtitle(locale, { tool }));
  const shared = useSharedFolder(props)(account, account.configDir ?? '');
  type Changes = Parameters<typeof settings.change<'editAccount'>>[2]['changes'];
  const change = (key: keyof Changes & string, value: Changes[keyof Changes] | undefined) => void settings.change(key, 'editAccount', { name, changes: { [key]: value === undefined || value === '' ? null : value } });
  const text = (key: 'displayName' | 'label' | 'command' | 'configDir', title: string, detail: string, more: { placeholder?: string; maxLength?: number } = {}) => (
    <Row title={title} detail={detail} problem={problem(key)}><SaveField label={title} className="w-56" value={account[key] ?? ''} {...more} save={(next) => change(key, next.trim())} /></Row>
  );
  const remove = async () => {
    const said = await ask({ title: copy.providersRemoveAlert(locale, { account: accountName(account) }), detail: copy.providersRemoveMessage(locale), action: copy.providersRemove(locale), destructive: true });
    if (said !== undefined && (await settings.change('remove', 'removeAccount', { name })) !== undefined) open(`providers/${harness}`);
  };
  const isOut = account.found && account.state === 'signedOut';
  const signInId = useId();
  return (
    <>
      {isOut && <RowGroup><Row title={<span id={signInId}>{copy.providersStatus(locale, { which: 'signedOut' })}</span>} detail={copy.onboardingDetailNotSignedIn(locale)} below={<CopyLine text={commandOf(account, 'signIn')} />} /></RowGroup>}
      {account.state === 'ready' && uses.length === 0 && isChatHarness(harness) === false && <RowGroup><Row title={copy.providersNotUsed(locale)} detail={copy.providersUseInRoleDetail(locale)}><Button size="sm" variant="secondary" onClick={() => open('roles')}>{copy.providersOpenRoles(locale)}</Button></Row></RowGroup>}
      <RowGroup title={copy.providersGroupName(locale)}>
        {text('displayName', copy.providersDisplayName(locale), copy.providersDisplayNameDetail(locale, { account: name }), { maxLength: 60, placeholder: name })}
        {text('label', copy.providersLabel(locale), copy.providersLabelDetail(locale), { maxLength: 24, placeholder: accountName(account) })}
        <Row title={copy.providersIcon(locale)} detail={copy.providersIconDetail(locale)} problem={problem('icon')}><MarkPicker label={copy.providersIcon(locale)} shown={<AccountMark account={account} className="size-4.5!" />} value={account.icon ?? ''} choices={[{ value: '', words: copy.providersToolMark(locale), mark: <AccountMark account={{ name, harness }} className="size-4!" /> }, ...icons.map((which) => ({ value: which as string, words: copy.providersIconName(locale, { which }), mark: which === 'letter' ? <AccountMark account={{ name, harness, label: account.label, icon: which }} className="size-4!" /> : iconMark(which) }))]} choose={(icon) => change('icon', icon)} /></Row>
        <Row title={copy.providersColor(locale)} detail={copy.providersColorDetail(locale)} problem={problem('color')}><MarkPicker label={copy.providersColor(locale)} className="bg-transparent" shown={account.color ? colorMark(account.color) : noColorMark} value={account.color ?? ''} choices={[{ value: '', words: copy.providersColorName(locale, { which: 'none' }), mark: noColorMark }, ...colors.map((which) => ({ value: which as string, words: copy.providersColorName(locale, { which }), mark: colorMark(which) }))]} choose={(color) => change('color', color)} /></Row>
      </RowGroup>
      <RowGroup title={copy.providersGroupDefaults(locale)}>
        <Row title={copy.providersDefaultModel(locale)} detail={copy.providersDefaultModelDetail(locale)} problem={problem('model')}><ChoiceSelect label={copy.providersDefaultModel(locale)} value={account.model ?? ''} choices={[{ value: '', words: copy.providersUseDefault(locale) }, ...models.map(({ id, label }) => ({ value: id, words: label }))]} choose={(model) => change('model', model)} /></Row>
        {harness !== 'agy' && <Row title={copy.providersDefaultEffort(locale)} detail={copy.providersDefaultEffortDetail(locale)} problem={problem('effort')}><ChoiceSelect label={copy.providersDefaultEffort(locale)} value={account.effort ?? ''} choices={[{ value: '', words: copy.providersUseDefault(locale) }, ...(models.find(({ id }) => id === account.model)?.efforts ?? roleEfforts).map((level) => ({ value: level, words: level }))]} choose={(effort) => change('effort', effort)} /></Row>}
      </RowGroup>
      <RowGroup title={copy.providersGroupRuns(locale)}>
        {text('command', copy.providersBinaryPath(locale), copy.providersBinaryDetail(locale, { harness: tool }), { placeholder: copy.providersBinaryPlaceholder(locale, { harness }) })}
        {variable && text('configDir', copy.providersConfigFolder(locale), [copy.providersConfigFolderDetail(locale, { variable }), shared].filter(Boolean).join(' '), { placeholder: copy.providersConfigFolderPlaceholder(locale, { harness }) })}
      </RowGroup>
      <RowGroup title={copy.providersGroupAdvanced(locale)}>
        {variable && <Row title={copy.providersAutoCompact(locale)} detail={copy.providersAutoCompactDetail(locale)} problem={problem('autoCompact')}><ChoiceSelect label={copy.providersAutoCompact(locale)} value={compacts} choices={[{ value: '', words: copy.providersUseDefault(locale) }, ...[...new Set([...(harness === 'claude' ? ['auto'] : []), ...compactSteps, ...(compacts ? [compacts] : [])])].map((step) => ({ value: step, words: step === 'auto' ? step : Number(step).toLocaleString(locale) }))]} choose={(step) => change('autoCompact', step === '' || step === 'auto' ? step : Number(step))} /></Row>}
        {harness === 'claude' && <Row title={copy.providersCompactIdle(locale)} detail={copy.providersCompactIdleDetail(locale)} problem={problem('idleCompaction')}><ChoiceSelect label={copy.providersCompactIdle(locale)} value={account.idleCompaction === undefined ? '' : String(account.idleCompaction)} choices={[{ value: '', words: copy.providersIdle(locale, { which: 'useDefault' }) }, { value: 'false', words: copy.providersIdle(locale, { which: 'never' }) }, { value: 'true', words: copy.providersIdle(locale, { which: 'always' }) }]} choose={(next) => change('idleCompaction', next === '' ? undefined : next === 'true')} /></Row>}
        <Row title={copy.providersLaunchArgs(locale)} detail={copy.providersLaunchArgsDetail(locale, { harness: tool })} problem={problem('launchArgs')} below={<SaveField label={copy.providersLaunchArgs(locale)} lines={3} className="font-mono text-xs" value={(account.launchArgs ?? []).join('\n')} save={(typed) => {
          const lines = typed.split('\n').map((line) => line.trim()).filter((line) => line !== '');
          change('launchArgs', lines.length === 0 ? undefined : lines);
        }} />} />
      </RowGroup>
      <RowGroup>
        <Row title={copy.providersRemoveTitle(locale)} detail={copy.providersRemoveDetail(locale)} problem={problem('remove')}><Button size="sm" variant="destructive" onClick={() => void remove()}>{copy.providersRemoveButton(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
