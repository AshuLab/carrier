import { ChevronDownIcon, RefreshCwIcon } from 'lucide-react';
import { useCallback, useEffect, useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import type { SessionsReplies } from '../../../connection/protocol.ts';
import { fold } from '../../../core/base/fold.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { roleSkills, skillAnswer, skillInvocation, type SkillStage, type StageSkill } from '../../../core/settings/role-skills.ts';
import type { FleetConfig, RoleRow } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';
import { NewSkill } from './NewSkill.tsx';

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
  const isLead = row.key === 'leadReviewer' && row.extra === false;
  const words = (stage: SkillStage) => ({ ship: 'first', fix: 'answer', review: isLead ? 'leadReview' : 'review', publish: isLead ? 'leadPost' : 'post' } as const)[stage];
  const line = isReading ? copy.rolesSkillListReading(locale) : isFailed || list === undefined ? copy.rolesSkillListFailed(locale)
    : (list.approximate ? copy.rolesSkillListLineApproximate : copy.rolesSkillListLine)(locale, { harness: harnessNames[list.harness], account: list.account, count: list.skills.length, when: copy.rolesSkillListNow(locale) });
  return (
    <RowGroup title={copy.rolesGroupSkills(locale)} note={<>{line}<br />{copy.rolesSkillsFooter(locale)}</>} action={<Button size="icon-sm" variant="ghost" aria-label={copy.rolesPickerRefresh(locale)} disabled={isReading} onClick={() => look(true)}><RefreshCwIcon /></Button>}>
      {roleSkills(config, row.key, row.extra).map((skill) => {
        const { stage, name, origin } = skill;
        const answer = name === null || list === undefined ? undefined : skillAnswer(list, { name, origin });
        const which = words(stage);
        return (
          <Row key={stage} title={copy.rolesStageTitle(locale, { which })} problem={problem(`skill ${stage}`)} detail={
            <>
              {copy.rolesStageDetail(locale, { which })}<br />
              {name === null ? copy.rolesSkillNoPublish(locale) : copy.rolesRunsAs(locale, { invocation: skillInvocation(name, list?.harness) })} · {copy.rolesSkillOrigin(locale, { which: origin })}
              {answer !== undefined && answer !== 'found' && <><br /><span className={answer === 'missing' ? 'text-destructive' : undefined}>{copy.rolesSkillDot(locale, { which: answer, harness: harnessNames[list!.harness] })}</span></>}
            </>
          }>
            <SkillPicker skill={skill} list={list} choose={(next) => void choose(stage, next)} create={(called) => setWriting({ stage, name: called })} />
          </Row>
        );
      })}
      {writing && <NewSkill {...{ settings, list }} stage={writing.stage} stageWords={copy.rolesStageTitle(locale, { which: words(writing.stage) })} startName={writing.name} close={() => setWriting(undefined)} created={async (name) => {
        look(true);
        return (await choose(writing.stage, name)) !== undefined;
      }} />}
    </RowGroup>
  );
}

const groups = ['solve', 'own', 'plugin', 'claudeAI'] as const;
const item = 'flex w-full flex-col rounded-md px-2 py-1.5 text-left text-sm outline-none hover:bg-muted focus-visible:bg-muted disabled:opacity-50';

function SkillPicker({ skill: { stage, name }, list, choose, create }: { skill: StageSkill; list?: List; choose(name: string | null): void; create(name: string): void }) {
  const [isOpen, setOpen] = useState(false);
  const [typed, setTyped] = useState('');
  const words = fold(typed.trim().replace(/^[/$]/, ''));
  const shown = (list?.skills ?? []).filter((one) => fold(`${one.name} ${one.description}`).includes(words));
  const pick = (act: () => void) => () => {
    setOpen(false);
    setTyped('');
    act();
  };
  const plain = typed.trim().replace(/^[/$]/, '');
  return (
    <Popover open={isOpen} onOpenChange={setOpen}>
      <PopoverTrigger render={<Button size="sm" variant="outline" className="max-w-52" />}><span className="truncate">{name ?? copy.rolesNone(locale)}</span><ChevronDownIcon /></PopoverTrigger>
      <PopoverContent align="end" className="flex max-h-96 w-80 flex-col gap-1 p-2">
        <Input autoFocus aria-label={copy.rolesPickerFilter(locale)} placeholder={copy.rolesPickerFilter(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} />
        <div className="min-h-0 overflow-y-auto">
          {words === '' && <button type="button" className={item} onClick={pick(() => choose(null))}>{copy.rolesSkillOrigin(locale, { which: 'solve' })}<span className="text-xs text-muted-foreground">{copy.rolesPickerDefaultDetail(locale)}</span></button>}
          {words === '' && stage === 'publish' && <button type="button" className={item} onClick={pick(() => choose('none'))}>{copy.rolesNone(locale)}<span className="text-xs text-muted-foreground">{copy.rolesSkillNoPublish(locale)}</span></button>}
          {groups.map((origin) => {
            const mine = shown.filter((one) => one.origin === origin);
            return mine.length > 0 && (
              <div key={origin} role="group" aria-label={copy.rolesPickerGroup(locale, { which: origin })}>
                <p className="px-2 pt-2 pb-1 text-xs font-medium text-muted-foreground">{copy.rolesPickerGroup(locale, { which: origin })}</p>
                {mine.map((one) => <button key={one.name} type="button" disabled={one.on === false} className={item} onClick={pick(() => choose(one.name))}><span>{one.name} {one.on === false && <Badge variant="outline">{copy.rolesOff(locale)}</Badge>}</span><span className="line-clamp-2 text-xs text-muted-foreground">{one.description}</span></button>)}
              </div>
            );
          })}
          {plain !== '' && shown.some((one) => one.name === plain) === false && <button type="button" className={item} onClick={pick(() => choose(plain))}>{copy.rolesPickerUse(locale, { name: plain })}<span className="text-xs text-muted-foreground">{copy.rolesPickerUseDetail(locale)}</span></button>}
          <button type="button" className={item} onClick={pick(() => create(plain))}>{copy.rolesPickerNew(locale)}</button>
        </div>
      </PopoverContent>
    </Popover>
  );
}
