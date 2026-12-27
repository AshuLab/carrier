import { MoreHorizontalIcon } from '@/components/icons';
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { permissionsInTheWay } from '../../core/onboarding/onboarding.ts';
import { settingsPages } from '../../core/preferences/capabilities.ts';
import { settingsAt } from '../../core/settings/place.ts';
import { settingsStore } from '../../core/settings/settings.ts';
import { PageHeader } from '../shell/PageHeader.tsx';
import { keptPage, pageGroups, pageNames } from './page-names.ts';
import { usePreferences } from './preference-rows.tsx';
import { SettingsNav } from './SettingsNav.tsx';
import { SettingsPageOf } from './SettingsPageOf.tsx';
import type { SettingsParts } from './settings-props.ts';

const locale = navigator.language;

/** Settings: its pages at the side, or in a list over the page where there is no room, and the one that is open. */
export function SettingsView(props: SettingsParts) {
  const { where, platform, preferences, hosts } = props;
  const { page: path } = useSyncExternalStore(where.subscribe, where.state);
  const ask = useAsk();
  const pages = settingsPages(platform);
  const { page, inside } = settingsAt(path, pages);
  const settings = useMemo(() => settingsStore(hosts.find(LOCAL)!.connection), [hosts]);
  const content = useRef<HTMLDivElement>(null);
  const [wanted, setWanted] = useState<string>();
  const { title, detail } = pageNames[page];
  const kept = keptPage(page);
  const { permissions } = useSyncExternalStore(props.firstRun.subscribe, props.firstRun.state);
  const counts = { permissions: permissionsInTheWay(permissions, usePreferences(preferences)).length };
  const open = (next: string) => where.show('settings', next);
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
      <PageHeader where={where} title={title} subtitle={detail}>
        {kept && (
          <DropdownMenu>
            <DropdownMenuTrigger render={<Button variant="ghost" size="icon-sm" aria-label={copy.settingsPageActions(locale)} />}><MoreHorizontalIcon /></DropdownMenuTrigger>
            <DropdownMenuContent align="end" className="w-auto"><DropdownMenuItem onClick={() => void reset()}>{copy.settingsResetMenu(locale, { name: title })}</DropdownMenuItem></DropdownMenuContent>
          </DropdownMenu>
        )}
      </PageHeader>
      <div className="@container flex min-h-0 flex-1">
        <SettingsNav settings={settings} counts={counts} isDesktop={props.desktop !== undefined} pages={pages} page={page} open={(next, row) => {
          open(next);
          setWanted(row);
        }} />
        <div ref={content} className="min-w-0 flex-1 overflow-y-auto">
          <div className="mx-auto flex max-w-2xl flex-col gap-6 p-4 @3xl:p-6">
            <div className="@3xl:hidden"><ChoiceSelect label={copy.sidebarSettings(locale)} className="w-full" value={page} choices={pageGroups.flatMap((group) => group.pages).filter((one) => pages.includes(one)).map((one) => ({ value: one, words: pageNames[one].title }))} choose={open} /></div>
            <SettingsPageOf key={page} page={page} {...props} inside={inside} open={open} settings={settings} />
          </div>
        </div>
      </div>
    </>
  );
}
