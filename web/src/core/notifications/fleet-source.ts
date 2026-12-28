import type { EngineReplies } from '../../../../src/client/connection/protocol.ts';
import { isResting } from '../fleet/epics/rows.ts';
import type { Notice, Reading } from './notices.ts';

type Snapshot = Pick<EngineReplies['snapshot'], 'epics' | 'done' | 'problem'> & Partial<Pick<EngineReplies['snapshot'], 'watched'>>;

const nameOf = ({ repo, issue }: { repo: string; issue: number }) => `${repo}#${issue}`;
const needing = ({ epics }: Snapshot) => epics.filter((epic) => epic.status === 'needs_human' && isResting(epic) === false);
const reasonOf = ({ needsHumanReason: words, needsHumanCode: code, needsHumanParams: params }: Snapshot['epics'][number]) => (words ? { words, code, params } : null);

function newsOf(now: Snapshot, was: Snapshot): Notice[] {
  const asked = new Set(needing(was).map(nameOf));
  const ready = new Set(was.done.map(nameOf));
  const refused = new Set((was.watched ?? []).filter(({ ok }) => ok === false).map(({ repo }) => repo));
  return [
    ...needing(now).filter((epic) => asked.has(nameOf(epic)) === false).map((epic): Notice => ({ kind: 'epicNeedsYou', epic: { repo: epic.repo, issue: epic.issue }, reason: reasonOf(epic) })),
    ...now.done.filter((epic) => ready.has(nameOf(epic)) === false).map(({ repo, issue, prNumber }): Notice => ({ kind: 'epicReady', epic: { repo, issue }, prNumber })),
    ...(now.problem !== null && now.problem !== was.problem ? [{ kind: 'problem', what: 'fleet', text: now.problem } as const] : []),
    ...(now.watched ?? []).filter(({ ok, repo }) => ok === false && refused.has(repo) === false).map(({ repo, error }): Notice => ({ kind: 'problem', what: 'repo', repo, text: error })),
  ];
}

/** What Fleet says: an epic that needs a person, one ready to try, a problem, and that it stopped when nobody asked it to. The first snapshot is only where to start from. */
export function fleetSource() {
  let before: Snapshot | undefined;
  return ({ snapshot, stopped, asked }: { snapshot?: Snapshot; /** It is known not to run, which a connection that was lost is not. */ stopped: boolean; asked: boolean }): Reading => {
    if (stopped) {
      const news: Notice[] = before !== undefined && asked === false ? [{ kind: 'problem', what: 'stopped' }] : [];
      before = undefined;
      return { news, waiting: [] };
    }
    if (snapshot === undefined) return { news: [], waiting: [] };
    const news = before === undefined ? [] : newsOf(snapshot, before);
    before = snapshot;
    return {
      news,
      waiting: [
        ...needing(snapshot).map((epic) => ({ key: `epic ${nameOf(epic)}`, weight: 1, notice: { kind: 'epicNeedsYou', epic: { repo: epic.repo, issue: epic.issue }, reason: reasonOf(epic) } as const })),
        ...snapshot.done.map((epic) => ({ key: `ready ${nameOf(epic)}`, weight: 1 })),
      ],
    };
  };
}
