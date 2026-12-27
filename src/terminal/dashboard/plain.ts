import { formatDuration } from '../../format/duration.ts';
import { printable } from './printable.ts';
import type { PanelSnapshot } from '../../status/types.ts';
import { activeOf, reviewersLine } from './dashboard.ts';
import { finishedSections } from './ui-state.ts';

// The one-line-per-change form for a pipe (a terminal gets the dashboard). Pure: no ANSI.
export function renderPanel(s: PanelSnapshot): string[] {
  const { now, slots, queue, epics } = s;
  const lines = [`carrier  slots ${slots.busy}/${slots.total}  queue ${queue.length}${queue.length > 0 ? `: ${queue.map((q) => `${q.repo}#${q.issue}`).join(', ')}` : ''}`];
  if (s.stopping) lines[0] += '  stopping when the agents finish';
  for (const e of epics) {
    const parts = [
      `${e.repo}#${e.issue}`,
      e.status === 'needs_human' ? 'NEEDS HUMAN' : (activeOf(e) ?? 'starting'),
      ...(e.round === null ? [] : [`review ${e.round}/${e.maxReviews}`]),
      ...(e.slices && e.slices.total > 0 ? [`slices ${e.slices.done}/${e.slices.total}`] : []),
      `blockers ${e.blockers}`,
      `in stage ${formatDuration(now - e.stageSince)}`,
      e.lastActivityAt === null ? 'no activity' : `activity ${formatDuration(now - e.lastActivityAt)} ago`,
    ];
    lines.push(parts.join('  '), `  issue ${e.issueUrl}${e.prUrl ? `  PR ${e.prUrl}` : ''}`);
    if (e.reviewers) lines.push(`  reviewers: ${reviewersLine(e.reviewers)}`, ...e.reviewers.none.map((n) => `    ${n.slot}: ${printable(n.why)}`));
    if (e.needsHumanReason) lines.push(`  reason: ${printable(e.needsHumanReason)}`);
    if (e.resumeAt !== undefined) lines.push(`  resumes: ${e.resumeAt > now ? `in ${formatDuration(e.resumeAt - now)}` : 'at the next check'}`);
    if (e.retryAt !== undefined) lines.push(`  retries: ${e.retryAt > now ? `in ${formatDuration(e.retryAt - now)}` : 'at the next check'}`);
    if (e.lastError) lines.push(`  error: ${printable(e.lastError)}`);
  }
  for (const { status, rows, more } of finishedSections(s)) {
    const kind = status === 'merged' ? 'done' : 'cancelled';
    for (const f of rows) lines.push(`${kind}  ${f.repo}#${f.issue}${f.prNumber === null ? '' : `  PR #${f.prNumber}`}  ${formatDuration(Math.max(0, now - f.finishedAt))} ago${f.title ? `  ${printable(f.title)}` : ''}${f.cancelReason ? `  reason: ${printable(f.cancelReason)}` : ''}`);
    if (more > 0) lines.push(`${kind}  +${more} more`);
  }
  return lines;
}
