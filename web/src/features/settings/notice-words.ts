import type { Notice } from '../../core/notifications/notices.ts';

/** What a notice reads as. */
export function noticeWords(notice: Notice): { title: string; body: string } {
  if ('several' in notice) return { title: notice.kind === 'chatDone' ? `${notice.several} sessions are done` : `${notice.several} sessions need you`, body: '' };
  if ('session' in notice) {
    const title = notice.title ?? 'A session';
    if (notice.kind === 'chatDone') return { title, body: 'It is done.' };
    if (notice.kind === 'chatFailed') return { title, body: notice.why === 'preparation' ? 'It could not be prepared.' : 'It stopped on an error.' };
    return { title, body: notice.child ? 'A session it started needs you.' : 'It needs you.' };
  }
  if (notice.kind !== 'problem') {
    const title = `${notice.epic.repo} #${notice.epic.issue}`;
    return { title, body: notice.kind === 'epicReady' ? 'It is ready to test.' : (notice.reason ?? 'It needs you.') };
  }
  if (notice.what === 'stopped') return { title: 'Fleet stopped', body: '' };
  return notice.what === 'repo' ? { title: notice.repo, body: notice.text ?? 'Fleet cannot watch it.' } : { title: 'Fleet has a problem', body: notice.text };
}
