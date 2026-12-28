import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import type { ListedProject } from '../../../../../src/client/connection/protocol.ts';
import { PlusIcon } from '@/components/icons';
import { useScreenTitle } from '../screen-title.ts';
import { projectName } from './project-words.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { Projects } from '../../../core/projects/projects.ts';

const locale = navigator.language;
type Action = NonNullable<ListedProject['actions']>[number];

/** The commands that run for a new worktree or after a clone, in order. The host keeps the whole list each time. */
export function ProjectActions({ project, store, problem }: { project: ListedProject; store: Projects; problem?: string }) {
  const { path, actions = [] } = project;
  useScreenTitle(copy.projectsActionsTitle(locale), projectName(project));
  const save = (next: Action[]) => void store.change('actions', 'updateProjectActions', { path, actions: next });
  const change = (at: number, fields: Partial<Action>) => save(actions.map((action, index) => (index === at ? { ...action, ...fields } : action)));
  return (
    <RowGroup note={[actions.some(({ when }) => when === 'newWorktree') && copy.projectsActionsFooterNewWorktree(locale), actions.some(({ when }) => when === 'afterClone') && copy.projectsActionsFooterAfterClone(locale)].filter(Boolean).join(' ')} action={<Button size="sm" variant="secondary" onClick={() => save([...actions, { name: copy.projectsActionNamePrompt(locale), command: copy.projectsActionCommandPrompt(locale), when: 'newWorktree', on: false }])}><PlusIcon />{copy.projectsAddAction(locale)}</Button>}>
      {problem && <p role="alert" className="px-4 py-3 text-sm text-destructive">{problem}</p>}
      {actions.length === 0 && <p className="px-4 py-3 text-sm text-muted-foreground">{copy.projectsActionsDetail(locale)}</p>}
      {actions.map((action, at) => (
        <Row key={at} title={<SaveField label={copy.projectsName(locale)} value={action.name} save={(name) => change(at, { name: name.trim() })} />} below={
          <div className="flex flex-col gap-2">
            <SaveField label={copy.projectsActionCommand(locale)} lines={2} className="font-mono text-xs" value={action.command} save={(command) => change(at, { command })} />
            <div className="flex flex-wrap items-center gap-2">
              <span className="w-full text-xs text-muted-foreground">{copy.projectsActionCommandDetail(locale)}</span>
              <ChoiceSelect label={copy.projectsActionsTitle(locale)} value={action.when} choices={[{ value: 'newWorktree' as const, words: copy.projectsActionWhenNewWorktree(locale) }, { value: 'afterClone' as const, words: copy.projectsActionWhenAfterClone(locale) }]} choose={(when) => change(at, { when })} />
              <ChoiceSelect label={copy.projectsActionIfFails(locale)} value={action.onFail ?? 'warn'} choices={[{ value: 'warn' as const, words: copy.projectsActionOnFailWarn(locale) }, { value: 'stop' as const, words: copy.projectsActionOnFailStop(locale) }]} choose={(onFail) => change(at, { onFail })} />
              <Button size="sm" variant="ghost" className="ml-auto text-destructive" onClick={() => save(actions.filter((_, index) => index !== at))}>{copy.projectsActionDelete(locale, { name: action.name })}</Button>
            </div>
          </div>
        }>
          <Switch aria-label={copy.projectsActionEnable(locale, { name: action.name })} checked={action.on !== false} onCheckedChange={(on) => change(at, { on })} />
        </Row>
      ))}
    </RowGroup>
  );
}
