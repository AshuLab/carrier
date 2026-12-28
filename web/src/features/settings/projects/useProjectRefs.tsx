import { useSyncExternalStore } from 'react';
import { OTHER, useAsk } from '@/components/Ask';
import type { ListedProject } from '../../../../../src/client/connection/protocol.ts';
import type { Host } from '../../../core/app/hosts.ts';
import type { PreferencesStore } from '../../../../../src/client/preferences/preferences.ts';
import { timeAgoWords } from '../../../core/preferences/time.ts';
import type { ProjectRef, projectRefsStore } from '../../../core/projects/project-refs.ts';
import type { Projects } from '../../../core/projects/projects.ts';
import { refQuestion, type RefQuestion } from '../../../core/projects/ref-questions.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { usePreferences } from '../preference-rows.tsx';
import { RefRow } from './RefRow.tsx';

const locale = navigator.language;
export const categories = ['sessions', 'epics', 'other'] as const;
export type Category = (typeof categories)[number];
export type RefsProps = { host: Host; store: Projects; project: ListedProject; /** Kept while the person goes from the project to one of its lists, so a removal goes on. */ refs: ReturnType<typeof projectRefsStore>; preferences: PreferencesStore; /** Shows a folder, when it is on this machine. */ show?(path: string): void };

/** The worktrees and branches of a project with what each takes, how one is drawn and how they are removed. */
export function useProjectRefs({ host: { catalog }, store, project: { path }, refs, preferences, show }: RefsProps) {
  const state = useSyncExternalStore(refs.subscribe, refs.state);
  const { list, checked, removing, picked, failed } = state;
  const { disk, measuring } = useSyncExternalStore(store.subscribe, store.state);
  const { info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const chosen = usePreferences(preferences);
  const ask = useAsk();
  const folder = expand(path, info?.home ?? '');
  const { bytes, measuredAt, parts = {} } = disk[folder] ?? {};
  const main = list?.defaultBranch ?? 'main';
  const sizeOf = (at: string | null) => (at === null ? 0 : (parts[at] ?? 0));
  const remove = async (question: RefQuestion | undefined) => {
    if (question === undefined) return;
    const { title, message, answers: [first, other] } = question;
    const said = await ask({ title, detail: message, action: first.title, other: other?.title, destructive: true });
    if (said === undefined) return;
    await refs.remove((said === OTHER && other ? other : first).removals, sizeOf);
    void store.measure([path], 'now').catch(() => {});
  };
  const removeOne = async ({ id }: ProjectRef) => {
    const [found] = await refs.check([id]).catch(() => []);
    if (found) await remove(refQuestion(found, main, locale));
  };
  return {
    ...state, main, bytes, measuredAt, isMeasuring: measuring.includes(folder), chosen, remove,
    sizeOfAll: (some: ProjectRef[]) => some.reduce((sum, ref) => sum + (ref.where === 'worktree' ? sizeOf(ref.path) : 0), 0),
    /** What the main clone and each kind of worktree take. */
    sizes: list && ({ main: sizeOf(list.main.path), ...Object.fromEntries(categories.map((which) => [which, list.counts[which].worktrees.reduce((sum, at) => sum + sizeOf(at), 0)])) } as Record<'main' | Category, number>),
    row: (ref: ProjectRef, { dot, isPickable }: { dot?: string; isPickable?: boolean }) => (
      <RefRow
        key={ref.id} listed={ref} checked={checked[ref.id]} problem={failed[ref.id]?.message} isRemoving={removing.includes(ref.id)} remove={() => void removeOne(ref)} show={show} dot={dot}
        age={ref.where === 'main' || ref.at <= 0 ? undefined : timeAgoWords(ref.at, Date.now(), chosen, locale)} bytes={ref.path === null ? undefined : parts[ref.path]}
        {...(isPickable && { isPicked: picked.includes(ref.id), pick: (on: boolean) => refs.pick([ref.id], on) })}
      />
    ),
  };
}
