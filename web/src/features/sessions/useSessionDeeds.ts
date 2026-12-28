import { useAsk } from '@/components/Ask';
import { toast } from '@/components/ui/toast';
import { LOCAL, type Hosts } from '../../core/app/hosts.ts';
import { beginFrom } from '../../core/app/from-session.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { momentText, snoozeOffers } from '../../core/sessions/snooze.ts';
import { deleteWords, titleOf } from './session-words.ts';

const locale = navigator.language;
export type App = { hosts: Hosts; where: Navigation; preferences: PreferencesStore };

/** What the person does to one session of a list, asking first when something is lost. Why a host refused it is told in a toast. */
export function useSessionDeeds({ hosts, where, preferences }: App) {
  const ask = useAsk();
  return (row: SessionRow, filterBy?: () => void) => {
    const host = hosts.find(row.hostId)!;
    const { sessionActions: actions, catalog } = host;
    const { session } = row;
    const { id } = session;
    const told = (doing: Promise<unknown>) =>
      void doing.catch((error: Error) => error).then((failed) => {
        const problem = failed instanceof Error ? failed : actions.changes.state().problems[id];
        if (problem) toast.add({ type: 'error', title: titleOf(session), description: problem.message });
      });
    const archive = async () => {
      const agreed = (stops: string[]) => ask({ title: copy.archiveStopsTitle(locale, { title: titleOf(session) }), detail: copy.archiveStopsMessage(locale, { names: stops.join(', ') }), action: copy.sessionArchive(locale) });
      if (await actions.archive(session, async (stops) => (await agreed(stops)) !== undefined)) where.forget(row.hostId, id);
    };
    const remove = async () => {
      const losses = await actions.losses([session], preferences.state()['chat.confirmDelete']);
      const agreed = losses === undefined || (await ask({ title: copy.archiveDeleteTitle(locale, { title: titleOf(session) }), detail: deleteWords(losses), action: copy.sessionDelete(locale), destructive: true })) !== undefined;
      if (agreed && (await actions.remove([id])).length > 0) where.forget(row.hostId, id);
    };
    const rename = async () => {
      const title = await ask({ title: copy.alertRenameTitle(locale), action: copy.alertRenameButton(locale), text: session.title ?? '' });
      if (title !== undefined) await actions.rename(id, title);
    };
    const discardDraft = async () => {
      await actions.setDraft(id, null);
      const back = toast.add({
        title: copy.sessionDraftDeleted(locale),
        actionProps: {
          children: copy.sessionDraftUndo(locale),
          onClick: () => {
            toast.close(back);
            told(actions.setDraft(id, session.draft));
          },
        },
      });
    };
    const snoozeUntil = async () => {
      const now = Date.now();
      const usual = snoozeOffers(now).find(({ option }) => option === 'tomorrow')!.until;
      const said = await ask({ title: copy.snoozeMenuTitle(locale), action: copy.snoozeCustomConfirm(locale), text: momentText(usual), from: momentText(now) });
      if (said === undefined) return;
      const until = new Date(said).getTime();
      if (until > Date.now()) await actions.snooze(id, until);
      else throw new Error(copy.snoozeCustomPast(locale)); // the minute that was picked can pass while the question is open
    };
    return {
      chosen: preferences.state,
      open: () => where.open(row.hostId, { sessionId: id }),
      place: () => ({ projects: catalog.state().projects, home: catalog.state().info?.home }),
      stop: () => told(actions.stop(id)),
      pin: () => told(actions.pin(id, true)),
      unpin: () => told(actions.pin(id, false)),
      snooze: (until: number) => told(actions.snooze(id, until)),
      snoozeUntil: () => told(snoozeUntil()),
      bringBack: () => told(actions.snooze(id, null)),
      markRead: () => told(actions.markRead(session)),
      markUnread: () => told(actions.markUnread(id)),
      sleep: () => told(actions.sleep(id)),
      discardDraft: () => told(discardDraft()),
      rename: () => told(rename()),
      newTitle: () => told(actions.regenerateTitle(id)),
      archive: () => told(archive()),
      restore: () => told(actions.restore(id)),
      delete: () => told(remove()),
      newSession: () => beginFrom({ hosts, where }, row),
      projectSettings: () => where.settings.show(row.listed && `projects/${[row.listed.path, ...(row.hostId === LOCAL ? [] : [row.hostId])].map(encodeURIComponent).join('/')}`),
      filterBy,
    };
  };
}
export type SessionDeeds = ReturnType<ReturnType<typeof useSessionDeeds>>;
