import { FileMark } from '@/components/FileMark';
import { BellIcon, CopyIcon, FolderIcon, MicIcon, LockIcon, RefreshCwIcon, SearchIcon, SettingsIcon, TerminalIcon, Trash2Icon } from '@/components/icons';
import { RowGroup } from '@/components/Rows';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../../src/client/preferences/preferences.ts';
import { choicesOf, SelectRow, SliderRow } from '../preference-rows.tsx';
import { Preview } from '../Preview.tsx';

const locale = navigator.language;
const files = ['src/', 'docs/', 'a.ts', 'a.swift', 'a.py', 'package.json', 'README.md', 'a.css', 'Dockerfile', '.gitignore'];
const icons = [SearchIcon, SettingsIcon, FolderIcon, CopyIcon, BellIcon, Trash2Icon, RefreshCwIcon, LockIcon, MicIcon, TerminalIcon];

export const IconsGroup = ({ preferences }: { preferences: PreferencesStore }) => (
  <RowGroup title={copy.appearanceIcons(locale)}>
    <SelectRow preferences={preferences} name="appearance.iconSet" title={copy.appearanceIconSet(locale)} detail={copy.appearanceIconSetOwn(locale)} choices={[{ value: 'tabler', words: copy.choiceIconSetTabler(locale) }, { value: 'lucide', words: copy.choiceIconSetLucide(locale) }]} />
    <SliderRow preferences={preferences} name="appearance.iconWeight" title={copy.appearanceIconWeight(locale)} detail={copy.appearanceIconWeightDetail(locale)} min={1} max={2.5} step={0.25} words={(weight) => weight.toLocaleString(locale)} />
    <SelectRow preferences={preferences} name="appearance.fileIconSet" title={copy.appearanceFileIconSet(locale)} detail={copy.appearanceFileIconSetDetail(locale)} choices={choicesOf({ material: copy.choiceFileIconSetMaterial(locale), catppuccin: copy.choiceFileIconSetCatppuccin(locale), symbols: copy.choiceFileIconSetSymbols(locale), charmed: copy.choiceFileIconSetCharmed(locale) })} />
    <Preview>
      <div className="flex flex-col gap-4">
        <div className="flex flex-wrap justify-center gap-5">{icons.map((Icon, at) => <Icon key={at} className="size-5.5" />)}</div>
        <div className="flex flex-wrap justify-center gap-5">{files.map((path) => <FileMark key={path} path={path} folder={path.endsWith('/')} className="size-5.5" />)}</div>
      </div>
    </Preview>
  </RowGroup>
);
