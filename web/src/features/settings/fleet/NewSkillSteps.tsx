import { CheckIcon, ChevronDownIcon, FileIcon, ListIcon, SparklesIcon } from '@/components/icons';
import { Problem } from '@/components/Notice';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { Field, FieldDescription, FieldError, FieldLabel } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import { Spinner } from '@/components/ui/spinner';
import { Textarea } from '@/components/ui/textarea';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { skillFile, skillHints, SKILL_LIMITS } from '../../../core/settings/new-skill.ts';
import { skillInvocation, skillNameProblem, type SkillStage } from '../../../core/settings/role-skills.ts';
import type { SkillText } from '../../../core/settings/skill-templates.ts';
import type { SkillMade } from './NewSkill.tsx';

const locale = navigator.language;

/** What the stage gives the agent, what the skill does and what Fleet expects back; and the ways to begin. */
export function FitsStep({ stage, start, leave }: { stage: SkillStage; start(from: 'template' | 'nothing'): void; leave(): void }) {
  const guide = [[copy.rolesGuideGivesTitle(locale), copy.rolesGuideGives(locale, { which: stage })], [copy.rolesGuideWritesTitle(locale), copy.rolesGuideWrites(locale, { which: stage })], [copy.rolesGuideExpectsTitle(locale), copy.rolesGuideExpects(locale, { which: stage })]] as const;
  const way = (which: 'template' | 'nothing' | 'existing') => ({ title: copy.rolesNewStartTitle(locale, { which }), detail: copy.rolesNewStartDetail(locale, { which }) });
  return (
    <>
      {guide.map(([title, text]) => (
        <section key={title} className="text-sm">
          <h3 className="font-medium">{title}</h3>
          <ul className="mt-1 list-disc space-y-1 pl-5 text-muted-foreground">{text.split('\n').map((line) => <li key={line}>{line}</li>)}</ul>
        </section>
      ))}
      <RowGroup title={copy.rolesNewStartHeading(locale)}>
        <LinkRow icon={<SparklesIcon />} {...way('template')} value={<Badge>{copy.rolesNewStartRecommended(locale)}</Badge>} open={() => start('template')} />
        <LinkRow icon={<FileIcon />} {...way('nothing')} open={() => start('nothing')} />
        <LinkRow icon={<ListIcon />} {...way('existing')} open={leave} />
      </RowGroup>
    </>
  );
}

export function WriteStep({ stage, text, change, taken, problem }: { stage: SkillStage; text: SkillText; change(text: SkillText): void; taken: string[]; problem?: string }) {
  const { name, description, instructions } = text;
  const wrong = name === '' ? undefined : skillNameProblem(name, taken);
  const hints = skillHints(stage, text);
  return (
    <>
      {problem && <Problem>{problem}</Problem>}
      <Field data-invalid={wrong !== undefined || undefined}>
        <FieldLabel htmlFor="skill-name">{copy.rolesNewName(locale)}</FieldLabel>
        <Input id="skill-name" autoFocus className="font-mono" aria-invalid={wrong !== undefined} placeholder={copy.rolesNewNamePrompt(locale)} value={name} onChange={({ target }) => change({ ...text, name: target.value })} />
        {wrong ? <FieldError>{copy.rolesNewNameProblem(locale, { which: wrong, limit: SKILL_LIMITS.name, name })}</FieldError> : <FieldDescription>{copy.rolesNewNameDetail(locale)}</FieldDescription>}
      </Field>
      <Field><FieldLabel htmlFor="skill-description">{copy.rolesNewDescription(locale)}</FieldLabel><Input id="skill-description" maxLength={SKILL_LIMITS.description} value={description} onChange={({ target }) => change({ ...text, description: target.value })} /><FieldDescription>{copy.rolesNewDescriptionDetail(locale)}</FieldDescription></Field>
      <Field><FieldLabel htmlFor="skill-instructions">{copy.rolesNewInstructions(locale)}</FieldLabel><Textarea id="skill-instructions" className="max-h-72 font-mono text-xs" rows={12} maxLength={SKILL_LIMITS.instructions} value={instructions} onChange={({ target }) => change({ ...text, instructions: target.value })} /><FieldDescription>{copy.rolesNewInstructionsDetail(locale)}</FieldDescription></Field>
      <RowGroup title={copy.rolesNewHintsTitle(locale)} note={copy.rolesNewHintsNote(locale)} action={<span className="text-xs text-muted-foreground">{copy.rolesNewHintsCount(locale, { found: hints.filter(({ isMentioned }) => isMentioned).length, total: hints.length })}</span>}>
        {hints.map(({ which, isMentioned }) => {
          const label = copy.rolesNewHint(locale, { which });
          return <p key={which} className={`flex items-center gap-2.5 px-4 py-2.5 text-sm ${isMentioned ? '' : 'text-muted-foreground'}`}><span aria-hidden className="flex size-4 shrink-0 items-center justify-center">{isMentioned ? <CheckIcon className="size-4 text-emerald-600 dark:text-emerald-400" /> : '·'}</span><span className="sr-only">{copy.rolesNewHintSpoken(locale, { mentioned: isMentioned ? 'yes' : 'no', label })}</span><span aria-hidden>{label}</span></p>;
        })}
      </RowGroup>
      <Collapsible>
        <CollapsibleTrigger render={<Button variant="ghost" size="sm" className="-ml-2" />}>{copy.rolesNewFile(locale)}<ChevronDownIcon className="in-aria-expanded:rotate-180" /></CollapsibleTrigger>
        <CollapsibleContent><pre className="mt-1 max-h-60 overflow-y-auto rounded-lg bg-muted p-3 font-mono text-xs wrap-anywhere whitespace-pre-wrap">{skillFile(text)}</pre></CollapsibleContent>
      </Collapsible>
    </>
  );
}

type Summary = { text: SkillText; stageWords: string; harness?: string; made?: SkillMade; isWorking: boolean; /** Why the stage could not take it. */ problem?: string };
export function SummaryStep({ text: { name }, stageWords, harness, made, isWorking, problem }: Summary) {
  const invocation = skillInvocation(name, harness);
  const row = (which: 'stage' | 'name' | 'invoked' | 'written' | 'linked', words: string, isCode?: boolean) => <Row title={copy.rolesNewSummary(locale, { which })} detail={isCode ? <span className="font-mono">{words}</span> : words} />;
  const failed = made?.reply.links.flatMap((link) => (link.linked === false ? [link] : [])) ?? [];
  return (
    <>
      <RowGroup title={copy.rolesNewGroupWritten(locale)} note={copy.rolesNewLater(locale)}>
        {row('stage', stageWords)}
        {row('name', name, true)}
        {row('invoked', invocation, true)}
        {row('written', `~/.agents/skills/${name}/SKILL.md`, true)}
        {row('linked', copy.rolesNewLinked(locale))}
      </RowGroup>
      <div role="status" className="flex flex-col gap-1 text-sm">
        {isWorking ? <p className="flex items-center gap-2 text-muted-foreground"><Spinner role="presentation" />{copy.rolesNewCreating(locale)}</p> : made === undefined ? <p>{copy.rolesNewNothingYet(locale)}</p> : (
          <>
            {made.given === 'ready' && <><p className="font-medium">{copy.rolesNewReady(locale, { name, stage: stageWords })}</p><p className="text-muted-foreground">{copy.rolesNewReadyNote(locale, { invocation })}</p></>}
            {made.given === 'notChosen' && <p className="text-destructive">{copy.rolesNewNotChosen(locale, { stage: stageWords, problem: problem ?? '' })}</p>}
            {made.given === 'notListed' && <p className="text-destructive">{copy.rolesNewNotListed(locale, { path: made.reply.path })}</p>}
            {failed.map(({ path, error }) => <p key={path} className="text-destructive">{copy.rolesNewLinkLine(locale, { path, error })}</p>)}
            {made.given === 'notListed' && failed.length === 0 && <p className="text-muted-foreground">{copy.rolesNewNoLinkFailed(locale)}</p>}
          </>
        )}
      </div>
    </>
  );
}
