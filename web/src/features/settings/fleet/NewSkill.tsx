import { useState } from 'react';
import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from '@/components/ui/accordion';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Field, FieldDescription, FieldError, FieldLabel } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import type { SessionsReplies } from '../../../connection/protocol.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { skillInvocation, skillNameProblem, type SkillStage } from '../../../core/settings/role-skills.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';

const locale = navigator.language;
const LONGEST = { description: 1024, instructions: 12_000 };
type Props = Pick<SettingsProps, 'settings'> & { list?: SessionsReplies['listSkills']; stage: SkillStage; stageWords: string; startName: string; /** Gives it to the stage; whether it could. */ created(name: string): Promise<boolean>; close(): void };

/** Writes a skill for a stage: what the stage gives and expects, its text, and what came of it. */
export function NewSkill({ settings, list, stage, stageWords, startName, created, close }: Props) {
  const [name, setName] = useState(startName);
  const [description, setDescription] = useState('');
  const [instructions, setInstructions] = useState('');
  const [isCreating, setCreating] = useState(false);
  const [made, setMade] = useState<{ reply: SessionsReplies['createSkill']; isChosen: boolean }>();
  const problem = useProblem(settings);
  const wrong = name === '' ? undefined : skillNameProblem(name, (list?.skills ?? []).map((one) => one.name));
  const create = async () => {
    setCreating(true);
    const reply = await settings.change('newSkill', 'createSkill', { name, description: description.trim(), instructions });
    if (reply) setMade({ reply, isChosen: await created(name) });
    setCreating(false);
  };
  const guide = [[copy.rolesGuideGivesTitle(locale), copy.rolesGuideGives(locale, { which: stage })], [copy.rolesGuideWritesTitle(locale), copy.rolesGuideWrites(locale, { which: stage })], [copy.rolesGuideExpectsTitle(locale), copy.rolesGuideExpects(locale, { which: stage })]] as const;
  return (
    <Dialog open onOpenChange={(open) => open || close()}>
      <DialogContent className="max-h-[85vh] overflow-y-auto sm:max-w-2xl">
        <DialogHeader><DialogTitle>{copy.rolesSkillsNewTitle(locale)} · {stageWords}</DialogTitle></DialogHeader>
        {made ? (
          <div className="flex flex-col gap-2 text-sm">
            <p role="status">{made.isChosen ? copy.rolesNewReady(locale, { name, stage: stageWords }) : copy.rolesNewNotChosen(locale, { stage: stageWords, problem: problem(`skill ${stage}`) ?? '' })}</p>
            {made.isChosen && <p className="text-muted-foreground">{copy.rolesNewReadyNote(locale, { invocation: skillInvocation(name, list?.harness) })}</p>}
            <p className="font-mono text-xs wrap-anywhere">{made.reply.path}</p>
            {made.reply.links.map((link) => link.linked === false && <p key={link.path} className="text-destructive">{copy.rolesNewLinkLine(locale, { path: link.path, error: link.error })}</p>)}
            <p className="text-xs text-muted-foreground">{copy.rolesNewLater(locale)}</p>
          </div>
        ) : (
          <>
            <Accordion multiple>
              {guide.map(([title, text]) => (
                <AccordionItem key={title} value={title}>
                  <AccordionTrigger>{title}</AccordionTrigger>
                  <AccordionContent><ul className="list-disc space-y-1 pl-5 text-muted-foreground">{text.split('\n').map((line) => <li key={line}>{line}</li>)}</ul></AccordionContent>
                </AccordionItem>
              ))}
            </Accordion>
            <Field data-invalid={wrong !== undefined || undefined}>
              <FieldLabel htmlFor="skill-name">{copy.rolesNewName(locale)}</FieldLabel>
              <Input id="skill-name" aria-invalid={wrong !== undefined} placeholder={copy.rolesNewNamePrompt(locale)} value={name} onChange={({ target }) => setName(target.value)} />
              {wrong ? <FieldError>{copy.rolesNewNameProblem(locale, { which: wrong, limit: 64, name })}</FieldError> : <FieldDescription>{copy.rolesNewNameDetail(locale)}</FieldDescription>}
            </Field>
            <Field><FieldLabel htmlFor="skill-description">{copy.rolesNewDescription(locale)}</FieldLabel><Input id="skill-description" maxLength={LONGEST.description} value={description} onChange={({ target }) => setDescription(target.value)} /><FieldDescription>{copy.rolesNewDescriptionDetail(locale)}</FieldDescription></Field>
            <Field><FieldLabel htmlFor="skill-instructions">{copy.rolesNewInstructions(locale)}</FieldLabel><Textarea id="skill-instructions" className="max-h-72 font-mono text-xs" rows={8} maxLength={LONGEST.instructions} value={instructions} onChange={({ target }) => setInstructions(target.value)} /><FieldDescription>{copy.rolesNewInstructionsDetail(locale)}</FieldDescription></Field>
            {problem('newSkill') && <p role="alert" className="text-sm text-destructive">{copy.rolesNewFailed(locale, { reason: problem('newSkill')! })}</p>}
          </>
        )}
        <DialogFooter>
          {made === undefined && <Button disabled={isCreating || name === '' || wrong !== undefined || description.trim() === '' || instructions.trim() === ''} onClick={() => void create()}>{isCreating ? copy.rolesNewCreating(locale) : copy.rolesNewCreate(locale)}</Button>}
          {made && <Button onClick={close}>{copy.rolesNewDone(locale)}</Button>}
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
