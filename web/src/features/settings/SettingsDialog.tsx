import { ChevronLeftIcon, ChevronRightIcon, MoreHorizontalIcon, XIcon } from '@/components/icons';
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Button } from '@/components/ui/button';
import { Dialog, DialogClose, DialogContent, DialogDescription, DialogTitle } from '@/components/ui/dialog';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { permissionsInTheWay } from '../../core/onboarding/onboarding.ts';
import { settingsPages } from '../../core/preferences/capabilities.ts';
import { settingsAt } from '../../core/settings/place.ts';
import { settingsStore } from '../../core/settings/settings.ts';
import { keptPage, pageGroups, pageNames } from './page-names.ts';
import { usePreferences } from './preference-rows.tsx';
import { HeaderSlot } from './header-actions.tsx';
import { ScreenTitles, type ScreenTitle } from './screen-title.ts';
import { SettingsNav } from './SettingsNav.tsx';
import { SettingsPageOf } from './SettingsPageOf.tsx';
import type { SettingsParts } from './settings-props.ts';

const locale = navigator.language;

/** Settings, over the window. Esc, its button and a press beside it close it, but not one that is for a question asked over it. */
export function SettingsDialog(props: SettingsParts) {
  const { settings } = props.where;
  const { isOpen } = useSyncExternalStore(settings.subscribe, settings.state);
  const close = (open: boolean, { reason, event }: { reason: string; event: Event }) => {
    const isBeside = event.target instanceof Element && event.target.matches('[data-slot=dialog-overlay]');
    const isCovered = document.querySelector('[role=alertdialog]') !== null;
    if (open || isCovered || (reason === 'outside-press' && isBeside === false)) return;
    settings.close();
  };
  return (
    <Dialog open={isOpen} onOpenChange={close}>
      <DialogContent showCloseButton={false} className="@container flex h-[min(46rem,calc(100svh-4rem))] gap-0 overflow-hidden p-0 sm:max-w-[min(64rem,calc(100%-4rem))]"><SettingsPages {...props} /></DialogContent>
    </Dialog>
  );
}

/** Its pages at the side, or in a list over the page where there is no room, and the one that is open. */
function SettingsPages(props: SettingsParts) {
  const { where, platform, preferences, hosts } = props;
  const { path } = useSyncExternalStore(where.settings.subscribe, where.settings.state);
  const ask = useAsk();
  const pages = settingsPages(platform);
  const { page, inside } = settingsAt(path, pages);
  const settings = useMemo(() => settingsStore(hosts.find(LOCAL)!.connection), [hosts]);
  const content = useRef<HTMLDivElement>(null);
  const [wanted, setWanted] = useState<string>();
  const { title, detail } = pageNames[page];
  const [screen, setScreen] = useState<ScreenTitle>();
  const [slot, setSlot] = useState<HTMLElement | null>(null);
  const shown = inside.length > 0 && screen ? screen : { title, detail };
  const kept = keptPage(page);
  const { permissions } = useSyncExternalStore(props.firstRun.subscribe, props.firstRun.state);
  const counts = { permissions: permissionsInTheWay(permissions, usePreferences(preferences)).length };
  const { show: open, back, forward, hasBack, hasForward } = where.settings;
  useEffect(() => void content.current?.scrollTo(0, 0), [path]);
  useEffect(() => {
    if (wanted === undefined) return;
    const found = [...(content.current?.querySelectorAll('h2, label, div, span') ?? [])].find((one) => one.childElementCount === 0 && one.textContent === wanted);
    void found?.scrollIntoView({ block: 'center' });
    setWanted(undefined);
  }, [wanted]);
  const reset = async () => {
    const said = await ask({ title: copy.settingsResetTitle(locale, { page: title }), detail: copy.settingsResetMessage(locale, { name: title }), action: copy.settingsResetConfirm(locale), destructive: true });
    if (said !== undefined && kept) preferences.reset(kept);
  };
  return (
    <>
      <SettingsNav hosts={hosts} settings={settings} counts={counts} isDesktop={props.desktop !== undefined} pages={pages} page={page} open={(next, row) => {
        open(next);
        setWanted(row);
      }} />
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="flex h-13 shrink-0 items-center gap-1 border-b px-3">
          <Button variant="ghost" size="icon-sm" aria-label={copy.settingsBack(locale)} title={copy.settingsBack(locale)} disabled={hasBack() === false} onClick={back}><ChevronLeftIcon /></Button>
          <Button variant="ghost" size="icon-sm" aria-label={copy.settingsForward(locale)} title={copy.settingsForward(locale)} disabled={hasForward() === false} onClick={forward}><ChevronRightIcon /></Button>
          <div className="ml-1 flex min-w-0 flex-1 flex-col gap-0.5">
            <DialogTitle className="truncate text-sm">{shown.title}</DialogTitle>
            <DialogDescription className="truncate text-xs">{shown.detail}</DialogDescription>
          </div>
          <div ref={setSlot} className="flex shrink-0 items-center gap-1.5 not-empty:mr-1" />
          {kept && (
            <DropdownMenu>
              <DropdownMenuTrigger render={<Button variant="ghost" size="icon-sm" aria-label={copy.settingsPageActions(locale)} />}><MoreHorizontalIcon /></DropdownMenuTrigger>
              <DropdownMenuContent align="end" className="w-auto"><DropdownMenuItem onClick={() => void reset()}>{copy.settingsResetMenu(locale, { name: title })}</DropdownMenuItem></DropdownMenuContent>
            </DropdownMenu>
          )}
          <DialogClose render={<Button variant="ghost" size="icon-sm" aria-label={copy.chatClose(locale)} title={copy.chatClose(locale)} />}><XIcon /></DialogClose>
        </header>
        <div ref={content} className="min-w-0 flex-1 overflow-y-auto">
          <div className="mx-auto flex max-w-[47.5rem] flex-col gap-6 p-4 @3xl:p-6">
            <div className="@3xl:hidden"><ChoiceSelect label={copy.sidebarSettings(locale)} className="w-full" value={page} choices={pageGroups.flatMap((group) => group.pages).filter((one) => pages.includes(one)).map((one) => ({ value: one, words: pageNames[one].title }))} choose={(next) => open(next)} /></div>
            <HeaderSlot value={slot}><ScreenTitles value={setScreen}><SettingsPageOf key={page} page={page} {...props} inside={inside} open={open} settings={settings} /></ScreenTitles></HeaderSlot>
          </div>
        </div>
      </div>
    </>
  );
}
