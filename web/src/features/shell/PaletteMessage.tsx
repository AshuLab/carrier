import { Problem } from '@/components/Notice';
import type { CatalogState } from '../../../../src/client/host/catalog.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PaletteProject } from '../../core/palette/entries.ts';
import { projectName } from './palette-looks.tsx';

const locale = navigator.language;

/** The first message of a session: what it will start with, and what Return does. */
export function PaletteMessage({ of, settings, hasText, isStarting, problem }: { of: PaletteProject; settings: CatalogState['settings']; hasText: boolean; isStarting: boolean; problem: string }) {
  const { project } = of;
  const usual = settings?.newSession;
  const isWorktree = project.isGit && (project.defaults?.workIn === undefined ? usual?.workIn === 'newWorktree' : project.defaults.workIn === 'worktree');
  const facts: [string, string, string?][] = [
    [copy.paletteLineProject(locale), projectName(of), project.path],
    [copy.paletteLineAgent(locale), project.defaults?.agent || usual?.agent || copy.sessionsSettingsFirstProviderShort(locale)],
    [copy.paletteLineWorksIn(locale), isWorktree ? copy.projectsWorkInNewWorktree(locale) : copy.projectsWorkInBaseFolder(locale)],
  ];
  return (
    <div className="flex flex-col gap-2.5 p-4">
      <h3 className="text-xs font-medium text-muted-foreground">{hasText ? copy.paletteMessageTitleSend(locale) : copy.paletteMessageTitle(locale)}</h3>
      <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-1">
        {facts.map(([name, value, more]) => (
          <div key={name} className="contents"><dt className="text-muted-foreground">{name}</dt><dd className="truncate">{value}{more && <span className="ml-2 text-xs text-muted-foreground">{more}</span>}</dd></div>
        ))}
      </dl>
      <p role="status" className="text-xs text-muted-foreground">{isStarting ? copy.paletteMessageStarting(locale) : copy.paletteMessageNote(locale)}</p>
      {problem && <Problem>{problem}</Problem>}
    </div>
  );
}
