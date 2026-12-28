import { Trash2Icon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { ContextMenu, ContextMenuContent, ContextMenuItem, ContextMenuTrigger } from '@/components/ui/context-menu';
import { SidebarGroup, SidebarGroupLabel, SidebarMenu, SidebarMenuAction, SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import { toast } from '@/components/ui/toast';
import type { Host } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { DraftBadge } from './RowFace.tsx';
import type { NewSessionDraft } from '../../../../src/client/sessions/sessions.ts';

/** The new sessions of a host that were written and not sent. */
export function DraftsList({ host: { id, sessions, newSession }, where }: { host: Host; where: Navigation }) {
  const locale = navigator.language;
  const { drafts } = useSyncExternalStore(sessions.subscribe, sessions.state);
  const told = (doing: Promise<unknown>) => void doing.catch((error: Error) => toast.add({ type: 'error', title: error.message }));
  const remove = async (draft: NewSessionDraft) => {
    await newSession.deleteDraft(draft.id);
    const id = toast.add({
      title: copy.sessionDraftDeleted(locale),
      actionProps: {
        children: copy.sessionDraftUndo(locale),
        onClick: () => {
          toast.close(id);
          told(newSession.putBackDraft(draft));
        },
      },
    });
  };
  if (drafts.length === 0) return null;
  return (
    <SidebarGroup className="py-1">
      <SidebarGroupLabel>{copy.chatDraftsTitle(locale)}</SidebarGroupLabel>
      <SidebarMenu>
        {drafts.map((draft) => (
          <ContextMenu key={draft.id}>
            <ContextMenuTrigger render={<SidebarMenuItem />}>
              <SidebarMenuButton
                onClick={() => {
                  where.chooseHost(id);
                  told(newSession.openDraft(draft));
                }}
              >
                <span>{draft.text || (draft.files.length > 0 ? copy.sessionDraftAttachments(locale, { count: draft.files.length }) : copy.sessionDraftUntitled(locale))}</span><span className="ml-auto md:-mr-6 md:group-focus-within/menu-item:invisible md:group-hover/menu-item:invisible"><DraftBadge /></span>
              </SidebarMenuButton>
              <SidebarMenuAction showOnHover aria-label={copy.sessionDraftDiscard(locale)} title={copy.sessionDraftDiscard(locale)} onClick={() => told(remove(draft))}><Trash2Icon /></SidebarMenuAction>
            </ContextMenuTrigger>
            <ContextMenuContent><ContextMenuItem variant="destructive" onClick={() => told(remove(draft))}><Trash2Icon />{copy.sessionDraftDiscard(locale)}</ContextMenuItem></ContextMenuContent>
          </ContextMenu>
        ))}
      </SidebarMenu>
    </SidebarGroup>
  );
}
