import { Trash2Icon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { Badge } from '@/components/ui/badge';
import { SidebarGroup, SidebarMenu, SidebarMenuAction, SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import { toast } from '@/components/ui/toast';
import type { Host } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';

/** The new sessions of a host that were written and not sent. */
export function DraftsList({ host: { id, sessions, newSession }, where }: { host: Host; where: Navigation }) {
  const locale = navigator.language;
  const { drafts } = useSyncExternalStore(sessions.subscribe, sessions.state);
  const told = (doing: Promise<unknown>) => void doing.catch((error: Error) => toast.add({ type: 'error', title: error.message }));
  if (drafts.length === 0) return null;
  return (
    <SidebarGroup className="py-1">
      <SidebarMenu>
        {drafts.map((draft) => (
          <SidebarMenuItem key={draft.id}>
            <SidebarMenuButton
              onClick={() => {
                where.chooseHost(id);
                told(newSession.openDraft(draft));
              }}
            >
              <Badge variant="outline">{copy.sessionDraftBadge(locale)}</Badge><span>{draft.text || draft.files[0]?.name || copy.sessionDraftUntitled(locale)}</span>
            </SidebarMenuButton>
            <SidebarMenuAction showOnHover aria-label={copy.sessionDraftDiscard(locale)} title={copy.sessionDraftDiscard(locale)} onClick={() => told(newSession.deleteDraft(draft.id))}><Trash2Icon /></SidebarMenuAction>
          </SidebarMenuItem>
        ))}
      </SidebarMenu>
    </SidebarGroup>
  );
}
