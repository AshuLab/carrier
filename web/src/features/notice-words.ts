import { codedWords } from '../../../src/client/copy/coded.ts';
import * as copy from '../../../src/client/copy/copy.generated.ts';
import type { Notice } from '../core/notifications/notices.ts';

const locale = navigator.language;

/** What a notice reads as. `hosts` are the ones that are shown: a session says its own when there are several. */
export function noticeWords(notice: Notice, hosts: { id: string; name: string }[]): { title: string; body: string } {
  const nameOf = (id: string) => hosts.find((host) => host.id === id)?.name ?? id;
  if ('several' in notice) {
    const args = { count: String(notice.several), host: nameOf(notice.hostId) };
    return notice.kind === 'chatDone' ? { title: copy.notificationSessionsDoneTitle(locale, args), body: copy.notificationSessionsDoneBody(locale) } : { title: copy.notificationSessionsNeedAttentionTitle(locale, args), body: copy.notificationSessionsNeedAttentionBody(locale) };
  }
  if ('session' in notice) {
    const title = notice.title ?? copy.chatSessionUntitled(locale);
    const host = hosts.length > 1 ? nameOf(notice.session.hostId) : undefined;
    if (notice.kind === 'chatDone') return { title: copy.notificationChatDoneTitle(locale, { title }), body: host ? copy.notificationChatDoneBodyOnHost(locale, { host }) : copy.notificationChatDoneBody(locale) };
    if (notice.kind === 'chatFailed') return { title: copy.notificationSessionFailedTitle(locale, { title }), body: notice.why === 'preparation' ? copy.notificationSessionFailedPreparationBody(locale) : copy.notificationSessionFailedTurnBody(locale) };
    const body = notice.child ? copy.notificationSessionChildNeedsAttentionBody(locale) : host ? copy.notificationSessionNeedsAttentionBodyOnHost(locale, { host }) : copy.notificationSessionNeedsAttentionBody(locale);
    return { title: copy.notificationSessionNeedsAttentionTitle(locale, { title }), body };
  }
  if (notice.kind !== 'problem') {
    const epic = { repo: notice.epic.repo, issue: String(notice.epic.issue) };
    if (notice.kind === 'epicNeedsYou') return { title: copy.notificationEpicNeedsAttentionTitle(locale, epic), body: notice.reason ? codedWords(locale, notice.reason.words, notice.reason.code, notice.reason.params) : copy.notificationEpicNeedsAttentionBody(locale) };
    return { title: copy.notificationReadyTitle(locale, epic), body: notice.prNumber === null ? copy.notificationReadyBodyDone(locale) : copy.notificationReadyBodyPullRequest(locale, { number: String(notice.prNumber) }) };
  }
  if (notice.what === 'stopped') return { title: copy.notificationStoppedTitle(locale), body: copy.notificationStoppedBody(locale) };
  return notice.what === 'repo' ? { title: copy.notificationRefusedTitle(locale, notice), body: notice.text ?? copy.notificationRefusedBody(locale) } : { title: copy.notificationProblemTitle(locale), body: notice.text };
}
