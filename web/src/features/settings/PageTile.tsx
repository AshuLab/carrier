import {
  AudioLinesIcon, BellIcon, BrainIcon, CoffeeIcon, FolderIcon, HistoryIcon, InboxIcon, InfoIcon, KeyboardIcon, LockIcon, MessagesSquareIcon, MicIcon, PaintbrushIcon, PanelLeftIcon, PhoneIcon, ServerIcon, SettingsIcon, SlidersIcon, UserIcon, UsersIcon,
  type Icon,
} from '@/components/icons';
import type { CSSProperties } from 'react';
import type { SettingsPage } from '../../core/preferences/capabilities.ts';

const looks: Record<SettingsPage, [Icon, color: string]> = {
  server: [ServerIcon, 'var(--primary)'], hosts: [ServerIcon, '#30b0c7'],
  providers: [BrainIcon, '#af52de'], sessions: [HistoryIcon, '#5856d6'], projects: [FolderIcon, '#17bf94'],
  watching: [InboxIcon, '#34c759'], roles: [UsersIcon, '#ff9500'], identities: [UserIcon, '#5856d6'], behavior: [SlidersIcon, '#c08944'],
  general: [SettingsIcon, '#8e8e93'], appearance: [PaintbrushIcon, '#007aff'], notifications: [BellIcon, '#ff3b30'], keybindings: [KeyboardIcon, '#8e8e93'],
  chat: [MessagesSquareIcon, '#30b0c7'], sidebar: [PanelLeftIcon, '#32ade6'],
  dictation: [MicIcon, '#ff2d55'], calls: [PhoneIcon, '#34c759'], audio: [AudioLinesIcon, '#ff9500'],
  keepAwake: [CoffeeIcon, '#ffbb00'], permissions: [LockIcon, '#ff9500'], about: [InfoIcon, '#007aff'],
};

/** The mark of a page before its name, in the color it has in every app. */
export function PageTile({ page }: { page: SettingsPage }) {
  const [Mark, color] = looks[page];
  return <span aria-hidden style={{ '--tile': color } as CSSProperties} className="flex size-5 shrink-0 items-center justify-center rounded-[0.3125rem] bg-linear-to-b from-[color-mix(in_oklab,var(--tile),white_18%)] to-[color-mix(in_oklab,var(--tile),black_10%)] text-white inset-ring inset-ring-black/15"><Mark className="size-3!" /></span>;
}
