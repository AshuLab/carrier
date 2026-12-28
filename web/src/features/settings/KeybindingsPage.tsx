import { useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { comboWords } from '../../core/preferences/global-keys.ts';
import { comboOf, shortcutTable, type ShortcutCommand } from '../../core/preferences/shortcuts.ts';
import { commandNames } from '../shell/command-names.ts';
import { KeyRecorder } from './KeyRecorder.tsx';
import { usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const groups: { title: string; commands: ShortcutCommand[] }[] = [
  { title: copy.shortcutGroupGoTo(locale), commands: ['sessions', 'carrier', 'archive', 'back', 'forward', 'palette', 'quickOpen'] },
  { title: copy.shortcutGroupSessions(locale), commands: ['newSession', 'newScratch', 'search', 'nextSession', 'previousSession', 'archiveSession'] },
  { title: copy.shortcutGroupConversation(locale), commands: ['focusBox', 'stopAgent', 'latestMessage', 'foldTools', 'copyAnswer', 'takeSuggestion', 'nextSuggestionTab'] },
  { title: copy.shortcutGroupCarrier(locale), commands: ['startOrStop', 'pauseOrResume', 'checkNow'] },
];

export function KeybindingsPage({ preferences, platform }: SettingsProps) {
  usePreferences(preferences);
  const table = shortcutTable(preferences, platform);
  const [problems, setProblems] = useState<Partial<Record<ShortcutCommand, string>>>({});
  const problemOf = (combo: string, command: ShortcutCommand) => {
    const problem = table.problemOf(combo, command);
    if (problem === undefined) return undefined;
    if (problem.why === 'taken') return copy.keybindingsAlso(locale, { action: commandNames[problem.by] });
    return problem.why === 'browser' ? copy.keybindingsBrowsers(locale, { combo: comboWords(combo, platform.mac) }) : copy.keybindingsSystems(locale, { combo: comboWords(combo, platform.mac) });
  };
  const row = (command: ShortcutCommand) => {
    const combo = table.comboFor(command);
    const said = (problem: string | undefined) => setProblems((now) => ({ ...now, [command]: problem }));
    const kept = combo !== undefined && table.works(command) === false ? copy.keybindingsBrowsers(locale, { combo: comboWords(combo, platform.mac) }) : undefined;
    const own = table.defaultFor(command);
    return (
      <Row key={command} title={commandNames[command]} problem={problems[command]} detail={kept ?? (own ? copy.settingsIndexShortcutDefault(locale, { combo: comboWords(own, platform.mac) }) : copy.settingsIndexShortcutNone(locale))}>
        {table.isDefault(command) || <Button variant="ghost" size="sm" aria-label={copy.keybindingsBackToDefault(locale, { action: commandNames[command] })} onClick={() => {
          table.reset(command);
          said(undefined);
        }}>{copy.keybindingsDefaultButton(locale)}</Button>}
        <KeyRecorder label={commandNames[command]} combo={combo} mac={platform.mac} read={(press) => comboOf(press, platform)} problemOf={(next) => problemOf(next, command)} save={(next) => table.set(command, next)} said={said} />
      </Row>
    );
  };
  return groups.map(({ title, commands }, at) => <RowGroup key={title} title={title} note={at === 0 ? copy.keybindingsFooter(locale) : undefined}>{commands.map(row)}</RowGroup>);
}
