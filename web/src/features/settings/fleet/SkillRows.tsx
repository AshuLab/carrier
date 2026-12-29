import { InfoIcon, RefreshCwIcon } from '@/components/icons';
import { useCallback, useEffect, useState, type ReactNode } from 'react';
import { Dot } from '@/components/Dot';
import { Notice } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Combobox, ComboboxContent, ComboboxGroup, ComboboxInput, ComboboxItem, ComboboxLabel, ComboboxList, ComboboxTrigger } from '@/components/ui/combobox';
import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import { fold } from '../../../../../src/client/base/fold.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { roleSkills, skillAnswer, skillInvocation, skillNameProblem, type SkillStage, type StageSkill } from '../../../core/settings/role-skills.ts';
import type { FleetConfig, RoleRow } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';
import { NewSkill, type SkillGiven } from './NewSkill.tsx';

const locale = navigator.language;
type List = SessionsReplies['listSkills'];
type Role = Parameters<SettingsProps['settings']['skills']>[0];
const harnessNames = { claude: 'Claude Code', codex: 'Codex', agy: 'Antigravity' };

/** The skill each stage of a role runs, whether its account has it, and changing it for another or for a new one. */
export function SkillRows({ settings, config, row, role }: SettingsProps & { config: FleetConfig; row: RoleRow; role: Role }) {
  const problem = useProblem(settings);
  const [read, setRead] = useState<{ list?: List; isFailed: boolean; isReading: boolean }>({ isFailed: false, isReading: true });
  const [writing, setWriting] = useState<{ stage: SkillStage; name: string }>();
  const account = row.value.provider;
  const look = useCallback((fresh: boolean) => {
    setRead(({ list }) => ({ list, isFailed: false, isReading: true }));
    settings.skills(role, fresh).then((list) => setRead({ list, isFailed: false, isReading: false }), () => setRead({ isFailed: true, isReading: false }));
  }, [settings, JSON.stringify(role)]);
  useEffect(() => look(false), [look, account]);
  const { list, isFailed, isReading } = read;
  const choose = (stage: SkillStage, name: string | null) => settings.change(`skill ${stage}`, 'editSkills', { role, skills: { [stage]: name } });
  /** Only a skill the account has is given to a stage: with another the epics would stop. */
  const give = async (name: string): Promise<SkillGiven> => {
    const fresh = await settings.skills(role, true).catch(() => undefined);
    if (fresh) setRead({ list: fresh, isFailed: false, isReading: false });
    if (fresh === undefined || skillAnswer(fresh, { name, origin: 'role' }) !== 'found') return 'notListed';
    return (await choose(writing!.stage, name)) === undefined ? 'notChosen' : 'ready';
  };
  const isLead = row.key === 'leadReviewer' && row.extra === false;
  const stages = roleSkills(config, row.key, row.extra);
  const missing = list?.approximate !== false ? [] : stages.filter(({ name, origin }, at) => name !== null && skillAnswer(list, { name, origin }) === 'missing' && stages.findIndex((one) => one.name === name) === at);
  const words = (stage: SkillStage) => ({ ship: 'first', fix: 'answer', review: isLead ? 'leadReview' : 'review', publish: isLead ? 'leadPost' : 'post' } as const)[stage];
  const line = isReading ? copy.rolesSkillListReading(locale) : isFailed || list === undefined ? copy.rolesSkillListFailed(locale)
    : (list.approximate ? copy.rolesSkillListLineApproximate : copy.rolesSkillListLine)(locale, { harness: harnessNames[list.harness], account: list.account, count: list.skills.length, when: copy.rolesSkillListNow(locale) });
  return (
    <>
    {missing.map(({ stage, name }) => <Notice key={name} action={skillNameProblem(name!, []) === undefined && <Button size="sm" variant="secondary" onClick={() => setWriting({ stage, name: name! })}>{copy.rolesPickerCreate(locale, { name: name! })}</Button>}>{copy.rolesSkillMissing(locale, { name: name!, reason: copy.sidebarNeedSkillMissing(locale) })}</Notice>)}
    <RowGroup title={copy.rolesGroupSkills(locale)} note={<>{line}<br />{copy.rolesSkillsFooter(locale)}</>} action={<Button size="icon-sm" variant="ghost" aria-label={copy.rolesPickerRefresh(locale)} disabled={isReading} onClick={() => look(true)}><RefreshCwIcon /></Button>}>
      {stages.map((skill) => {
        const { stage, name, origin } = skill;
        const answer = name === null || list === undefined ? undefined : skillAnswer(list, { name, origin });
        const which = words(stage);
        return (
          <Row key={stage} title={<>{copy.rolesStageTitle(locale, { which })}{list && <Button size="icon-xs" variant="ghost" className="-my-1 text-muted-foreground" aria-label={copy.rolesGuideOpen(locale, { stage: copy.rolesStageTitle(locale, { which }) })} title={copy.rolesGuideOpen(locale, { stage: copy.rolesStageTitle(locale, { which }) })} onClick={() => setWriting({ stage, name: '' })}><InfoIcon /></Button>}</>} problem={problem(`skill ${stage}`)} detail={
            <>{copy.rolesStageDetail(locale, { which })}<br /><span className="font-mono text-[0.6875rem]">{name === null ? copy.rolesSkillNoPublish(locale) : copy.rolesRunsAs(locale, { invocation: skillInvocation(name, list?.harness) })}</span></>
          }>
            {answer !== undefined && <span role="img" title={copy.rolesSkillDot(locale, { which: answer, harness: harnessNames[list!.harness] })} aria-label={copy.rolesSkillDot(locale, { which: answer, harness: harnessNames[list!.harness] })}><Dot tone={({ found: 'good', missing: 'attention' } as const)[answer as 'found' | 'missing'] ?? 'quiet'} /></span>}
            <Badge variant={origin === 'solve' ? 'secondary' : 'info'}>{copy.rolesSkillOrigin(locale, { which: origin })}</Badge>
            <SkillPicker skill={skill} list={list} choose={(next) => void choose(stage, next)} create={(called) => setWriting({ stage, name: called })} />
          </Row>
        );
      })}
      {writing === undefined && list && <Row title={copy.rolesSkillsNewTitle(locale)} detail={copy.rolesSkillsNewDetail(locale)}><Button size="sm" variant="secondary" onClick={() => setWriting({ stage: stages[0]!.stage, name: '' })}>{copy.rolesPickerNew(locale)}</Button></Row>}
      {writing && <NewSkill {...{ settings, list }} stage={writing.stage} stageWords={copy.rolesStageTitle(locale, { which: words(writing.stage) })} startName={writing.name} close={() => setWriting(undefined)} give={give} />}
    </RowGroup>
    </>
  );
}

// what no skill can be called
const DEFAULT = '/default';
const NEW = '/new';
const groups = ['solve', 'own', 'plugin', 'claudeAI'] as const;

function SkillPicker({ skill: { stage, name }, list, choose, create }: { skill: StageSkill; list?: List; choose(name: string | null): void; create(name: string): void }) {
  const [typed, setTyped] = useState('');
  const words = fold(typed.trim().replace(/^[/$]/, ''));
  const shown = (list?.skills ?? []).filter((one) => fold(`${one.name} ${one.description}`).includes(words));
  const plain = typed.trim().replace(/^[/$]/, '');
  const pick = (value: string | null) => {
    if (value === null) return;
    if (value === NEW) return create(plain);
    choose(value === DEFAULT ? null : value);
  };
  const line = (value: string, title: ReactNode, detail?: string, off?: boolean) => <ComboboxItem key={value} value={value} disabled={off}><span className="flex min-w-0 flex-col"><span>{title}</span>{detail && <span className="line-clamp-2 text-xs text-muted-foreground">{detail}</span>}</span></ComboboxItem>;
  return (
    <Combobox value={name ?? 'none'} inputValue={typed} onInputValueChange={setTyped} onValueChange={pick} onOpenChange={() => setTyped('')} filter={null}>
      <ComboboxTrigger isPlain render={<Button size="sm" variant="ghost" className="-mr-1.5 max-w-52 px-1.5 font-mono" />}><span className="truncate">{name ?? copy.rolesNone(locale)}</span></ComboboxTrigger>
      <ComboboxContent align="end" className="w-80">
        <ComboboxInput showTrigger={false} aria-label={copy.rolesPickerFilter(locale)} placeholder={copy.rolesPickerFilter(locale)} />
        <ComboboxList>
          {words === '' && line(DEFAULT, copy.rolesSkillOrigin(locale, { which: 'solve' }), copy.rolesPickerDefaultDetail(locale))}
          {words === '' && stage === 'publish' && line('none', copy.rolesNone(locale), copy.rolesSkillNoPublish(locale))}
          {groups.map((origin) => {
            const mine = shown.filter((one) => one.origin === origin);
            return mine.length > 0 && (
              <ComboboxGroup key={origin}>
                <ComboboxLabel>{copy.rolesPickerGroup(locale, { which: origin })}</ComboboxLabel>
                {mine.map((one) => line(one.name, <>{one.name} {one.on === false && <Badge variant="secondary">{copy.rolesOff(locale)}</Badge>}</>, one.description, one.on === false))}
              </ComboboxGroup>
            );
          })}
          {plain !== '' && shown.some((one) => one.name === plain) === false && line(plain, copy.rolesPickerUse(locale, { name: plain }), copy.rolesPickerUseDetail(locale))}
          {plain !== '' && shown.length === 0 && skillNameProblem(plain, []) === undefined ? line(NEW, copy.rolesPickerCreate(locale, { name: plain }), copy.rolesPickerCreateDetail(locale)) : line(NEW, copy.rolesPickerNew(locale), copy.rolesPickerNewDetail(locale))}
        </ComboboxList>
      </ComboboxContent>
    </Combobox>
  );
}
