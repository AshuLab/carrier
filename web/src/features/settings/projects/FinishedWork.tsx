import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { cleanupOf } from '../../../core/projects/project-refs.ts';
import { finishedWords, reportWords } from './ref-words.ts';
import type { useProjectRefs } from './useProjectRefs.tsx';

const locale = navigator.language;

/** The worktrees and branches whose work is in, which can go at once, and what the last time took. */
export function FinishedWork({ finished, bulk, removing, main, remove, sizeOfAll }: Pick<ReturnType<typeof useProjectRefs>, 'finished' | 'bulk' | 'removing' | 'main' | 'remove' | 'sizeOfAll'>) {
  if (finished.length === 0 && bulk === undefined) return null;
  const cleanUp = () => remove({ title: copy.projectsRefsCleanQuestion(locale, { count: finished.length }), message: copy.projectsRefsCleanSays(locale, { branch: main }), answers: [{ title: copy.projectsCleanUp(locale), removals: cleanupOf(finished) }] });
  return (
    <RowGroup title={copy.projectsRefsFinished(locale)}>
      {finished.length > 0 && <Row title={copy.projectsRefsFinishedTitle(locale, { branch: main })} detail={finishedWords(finished, sizeOfAll(finished))}><Button size="sm" variant="secondary" disabled={removing.length > 0} onClick={() => void cleanUp()}>{copy.projectsCleanUp(locale)}</Button></Row>}
      {bulk && <Row title={copy.projectsLastCleanUp(locale)} detail={<span role="status">{bulk.done + bulk.failed < bulk.total ? copy.projectsRefsRemovingOf(locale, { done: bulk.done + bulk.failed + 1, total: bulk.total }) : reportWords(bulk)}</span>} />}
    </RowGroup>
  );
}
