import { cn } from 'cn';
import { useRef, useState } from 'react';
import { CheckIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { isSkillWhole } from '../../../core/settings/new-skill.ts';
import type { SkillStage } from '../../../core/settings/role-skills.ts';
import { skillTemplates, type SkillText } from '../../../core/settings/skill-templates.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';
import { FitsStep, SummaryStep, WriteStep } from './NewSkillSteps.tsx';

const locale = navigator.language;
const steps = [
  { name: copy.rolesGuideFits(locale), caption: copy.rolesNewStepCaption(locale, { which: 'fits' }) },
  { name: copy.rolesNewStepName(locale, { which: 'write' }), caption: copy.rolesNewStepCaption(locale, { which: 'write' }) },
  { name: copy.rolesNewStepName(locale, { which: 'create' }), caption: copy.rolesNewStepCaption(locale, { which: 'create' }) },
];
/** What came of giving a skill that was written to its stage. */
export type SkillGiven = 'ready' | 'notListed' | 'notChosen';
export type SkillMade = { reply: SessionsReplies['createSkill']; given: SkillGiven };
type Props = Pick<SettingsProps, 'settings'> & { list?: SessionsReplies['listSkills']; stage: SkillStage; stageWords: string; startName: string; /** Gives it to the stage, once the account has it. */ give(name: string): Promise<SkillGiven>; close(): void };

/** Writes a skill for a stage, a step at a time: what the stage gives and expects, its text, and what will be written. */
export function NewSkill({ settings, list, stage, stageWords, startName, give, close }: Props) {
  const [at, setAt] = useState(startName === '' ? 0 : 1);
  const [text, setText] = useState<SkillText>({ name: startName, description: '', instructions: '' });
  const [isWorking, setWorking] = useState(false);
  const [made, setMade] = useState<SkillMade>();
  const rail = useRef<HTMLOListElement>(null);
  const problem = useProblem(settings);
  const taken = (list?.skills ?? []).map(({ name }) => name);
  const start = (from: 'template' | 'nothing') => {
    const template = skillTemplates[stage];
    setText({ name: text.name || (from === 'template' ? template.name : ''), description: from === 'template' ? template.description : '', instructions: from === 'template' ? template.instructions : '' });
    setAt(1);
  };
  const create = async () => {
    setWorking(true);
    const reply = made?.reply ?? (await settings.change('newSkill', 'createSkill', { ...text, description: text.description.trim() }));
    if (reply) setMade({ reply, given: await give(text.name) });
    else setAt(1); // what was refused is what was typed
    setWorking(false);
  };
  const isOver = made !== undefined && made.given !== 'notListed';
  return (
    <Dialog open onOpenChange={(open) => open || isWorking || close()}>
      <DialogContent initialFocus={rail} className="max-h-[85vh] overflow-y-auto sm:max-w-2xl">
        <DialogHeader>
          <DialogTitle>{copy.rolesSkillsNewTitle(locale)} · {stageWords}</DialogTitle>
          <DialogDescription>{at === 0 ? copy.rolesGuideLead(locale) : copy.rolesNewStepLine(locale, { which: at === 1 ? 'write' : 'create', stage: stageWords })}</DialogDescription>
        </DialogHeader>
        <ol ref={rail} tabIndex={-1} className="grid outline-none divide-y overflow-hidden rounded-lg border sm:grid-cols-3 sm:divide-x sm:divide-y-0">
          {steps.map(({ name, caption }, index) => {
            const [isDone, isHere] = [index < at, index === at];
            const spoken = copy.rolesNewStepSpoken(locale, { step: index + 1, count: steps.length, name, state: isDone ? 'done' : isHere ? 'current' : 'todo' });
            return (
              <li key={name} aria-current={isHere ? 'step' : undefined} className={cn(isHere && 'bg-muted')}>
                <Button variant="ghost" size="row" className="w-full gap-2.5 rounded-none px-3 py-2.5 font-medium disabled:opacity-100" aria-label={spoken} disabled={isDone === false || isWorking || made !== undefined} onClick={() => setAt(index)}>
                  <span aria-hidden className={cn('flex size-5 shrink-0 items-center justify-center rounded-full text-xs', isDone || isHere ? 'bg-primary text-primary-foreground' : 'bg-muted text-muted-foreground')}>{isDone ? <CheckIcon className="size-3" /> : index + 1}</span>
                  <span className="flex min-w-0 flex-col"><span className={cn(index > at && 'text-muted-foreground')}>{name}</span><span className="text-xs font-normal text-muted-foreground">{caption}</span></span>
                </Button>
              </li>
            );
          })}
        </ol>
        {at === 0 && <FitsStep stage={stage} start={start} leave={close} />}
        {at === 1 && <WriteStep stage={stage} text={text} change={setText} taken={taken} problem={problem('newSkill')} />}
        {at === 2 && <SummaryStep {...{ text, stageWords, made, isWorking }} harness={list?.harness} problem={problem(`skill ${stage}`)} />}
        {at > 0 && (
          <DialogFooter>
            {made === undefined && <Button variant="secondary" disabled={isWorking} onClick={() => setAt(at - 1)}>{copy.rolesNewBack(locale)}</Button>}
            {at === 1 && <Button disabled={isSkillWhole(text, taken) === false} onClick={() => setAt(2)}>{copy.rolesNewContinue(locale)}</Button>}
            {at === 2 && made && <Button variant={isOver ? 'default' : 'outline'} disabled={isWorking} onClick={close}>{copy.rolesNewDone(locale)}</Button>}
            {at === 2 && isOver === false && <Button disabled={isWorking} onClick={() => void create()}>{made ? copy.rolesNewTryAgain(locale) : copy.rolesNewCreate(locale)}</Button>}
          </DialogFooter>
        )}
      </DialogContent>
    </Dialog>
  );
}
