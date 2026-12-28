import { useRef, useState } from 'react';
import { Dot, type Tone } from '@/components/Dot';
import { ImageIcon, MessageSquarePlusIcon, PinIcon, XIcon } from '@/components/icons';
import { MarkGrid } from '@/components/MarkPicker';
import { colorMark, iconMark, noColorMark } from '@/components/mark-choices';
import { SaveField } from '@/components/SaveField';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import type { ListedProject } from '../../../connection/protocol.ts';
import type { Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { Projects } from '../../../core/projects/projects.ts';
import { initialsOf } from '../../../core/projects/tile.ts';
import { iconOf } from '../../../platform/project-icon.ts';
import { ProjectIcon } from '../../projects/ProjectIcon.tsx';
import { markWords, projectName } from './project-words.ts';

const locale = navigator.language;
const colors = ['red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink'] as const;
type Props = { host: Host; hostName: string; status: Tone; store: Projects; project: ListedProject; problem(key: string): string | undefined; /** Starts a session in it. */ start?(): void };

/** What a project is: its picture, its name, where it is and its tags, each changed in its place. */
export function ProjectHero({ host, hostName, status, store, project, problem, start }: Props) {
  const { path, repo, icon, tags = [], pinned } = project;
  const picture = useRef<HTMLInputElement>(null);
  const [iconProblem, setIconProblem] = useState<string>();
  const name = projectName(project);
  const changeIcon = (changes: Parameters<typeof store.change<'updateProjectIcon'>>[2]['changes']) => void store.change('icon', 'updateProjectIcon', { path, changes });
  const choosePicture = async (file: File | undefined) => {
    setIconProblem(undefined);
    if (file === undefined) return;
    try {
      await store.change('icon', 'setProjectIconImage', { path, ...(await iconOf(file)) });
    } catch (error) {
      setIconProblem((error as Error).message === 'tooDetailed' ? copy.projectsImageTooDetailed(locale) : copy.projectsImageUnreadable(locale));
    }
  };
  const wrong = iconProblem ?? problem('icon') ?? problem('name') ?? problem('tags') ?? problem('pin');
  return (
    <section className="flex flex-col gap-2 px-1">
      <div className="flex items-center gap-4">
        <Popover>
          <PopoverTrigger aria-label={copy.projectsChangeIcon(locale)} className="group/icon relative shrink-0 rounded-2xl outline-none focus-visible:ring-3 focus-visible:ring-ring">
            <ProjectIcon host={host} project={project} path={path} name={name} className="size-18 rounded-2xl after:rounded-2xl **:data-[slot=avatar-fallback]:rounded-2xl **:data-[slot=avatar-fallback]:text-2xl **:data-[slot=avatar-image]:rounded-2xl [&_svg]:size-8!" />
            <span aria-hidden className="absolute inset-0 grid place-items-center rounded-2xl bg-black/55 text-xs font-semibold text-white opacity-0 transition-opacity group-hover/icon:opacity-100 group-focus-visible/icon:opacity-100">{copy.projectsChange(locale)}</span>
          </PopoverTrigger>
          <PopoverContent align="start" className="w-auto gap-3 p-3">
            <span className="text-xs font-medium text-muted-foreground">{copy.projectsColor(locale)}</span>
            <MarkGrid label={copy.projectsColor(locale)} value={icon?.color ?? ''} choices={[{ value: '', words: copy.projectsIconAutoColor(locale), mark: noColorMark }, ...colors.map((which) => ({ value: which as string, words: copy.providersColorName(locale, { which }), mark: colorMark(which) }))]} choose={(color) => changeIcon({ color: color || null })} />
            <span className="text-xs font-medium text-muted-foreground">{copy.projectsMark(locale)}</span>
            <MarkGrid label={copy.projectsMark(locale)} value={icon?.mark ?? ''} choices={[{ value: '', words: copy.rolesInitials(locale), mark: <span className="text-xs font-semibold">{initialsOf(name)}</span> }, ...Object.entries(markWords).map(([value, words]) => ({ value, words, mark: iconMark(value) }))]} choose={(mark) => changeIcon({ mark: mark || null })} />
            <div className="flex gap-2">
              <Button size="sm" variant="secondary" className="rounded-full" onClick={() => picture.current?.click()}><ImageIcon />{copy.projectsChooseImage(locale)}</Button>
              {icon && <Button size="sm" variant="ghost" className="rounded-full" onClick={() => changeIcon({ color: null, mark: null, image: null })}>{copy.projectsReset(locale)}</Button>}
            </div>
          </PopoverContent>
        </Popover>
        <input ref={picture} type="file" accept="image/*" hidden onChange={({ target }) => {
          void choosePicture(target.files?.[0]);
          target.value = '';
        }} />
        <div className="flex min-w-0 flex-1 flex-col gap-1.5">
          <SaveField label={copy.projectsName(locale)} className="h-9 text-lg! font-semibold" value={project.name ?? ''} placeholder={name} save={(next) => void store.change('name', 'updateProject', { path, name: next.trim() || null })} />
          <p className="flex min-w-0 items-center gap-1.5 text-xs text-muted-foreground"><Dot tone={status} /><span className="text-foreground">{hostName}</span>{repo && <span className="truncate font-mono">· {repo}</span>}</p>
          <div className="flex flex-wrap items-center gap-1.5">
            {tags.map((tag) => <Badge key={tag} variant="secondary">{tag}<Button variant="ghost" size="icon-xs" className="-mr-1 size-4" aria-label={copy.projectsRemoveTagLabel(locale, { tag })} onClick={() => void store.change('tags', 'updateProjectTags', { path, add: [], remove: [tag] })}><XIcon /></Button></Badge>)}
            <form onSubmit={(event) => {
              event.preventDefault();
              const form = event.currentTarget;
              const tag = String(new FormData(form).get('tag')).trim().toLowerCase();
              if (tag !== '') void store.change('tags', 'updateProjectTags', { path, add: [tag], remove: [] }).then((done) => done && form.reset());
            }}><Input name="tag" aria-label={copy.projectsAddTag(locale)} placeholder={copy.projectsAddTag(locale)} className="h-5.5 w-24 rounded-full px-2.5 text-xs!" maxLength={40} /></form>
          </div>
        </div>
        <div className="flex shrink-0 flex-col items-stretch gap-1.5 self-start">
          {start && <Button size="sm" className="rounded-full" onClick={start}><MessageSquarePlusIcon />{copy.projectsNewSessionHere(locale)}</Button>}
          <Button size="sm" variant="secondary" className="rounded-full" aria-pressed={pinned === true} title={pinned ? copy.projectsUnpinHelp(locale) : copy.projectsPinHelp(locale)} onClick={() => void store.change('pin', 'updateProject', { path, pinned: pinned !== true })}><PinIcon className={pinned ? 'fill-current' : undefined} />{pinned ? copy.projectsPinned(locale) : copy.projectsPin(locale)}</Button>
        </div>
      </div>
      {wrong && <p role="alert" className="text-xs text-amber-700 dark:text-amber-400">{wrong}</p>}
    </section>
  );
}
