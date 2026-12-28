import type { ReactNode } from 'react';
import { Dot } from '@/components/Dot';
import { RowGroup } from '@/components/Rows';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../../src/client/preferences/preferences.ts';
import { SwitchRow } from '../preference-rows.tsx';
import { Preview } from '../Preview.tsx';

const locale = navigator.language;
const State = ({ words, children }: { words: string; children: ReactNode }) => (
  <div className="flex w-28 flex-col items-center gap-2 text-center text-xs text-muted-foreground"><span className="flex h-5 items-center">{children}</span>{words}</div>
);

export const StatesGroup = ({ preferences }: { preferences: PreferencesStore }) => (
  <RowGroup title={copy.appearanceAccessibility(locale)}>
    <SwitchRow preferences={preferences} name="appearance.statesByShape" title={copy.appearanceByShape(locale)} detail={copy.appearanceByShapeDetail(locale)} />
    <Preview>
      <div className="flex flex-wrap justify-center gap-y-3">
        <State words={copy.appearanceStateWorking(locale)}><Spinner aria-hidden className="text-muted-foreground" /></State>
        <State words={copy.appearanceStateNeedsAttention(locale)}><Dot tone="attention" /></State>
        <State words={copy.appearanceStateReady(locale)}><Dot tone="good" /></State>
        <State words={copy.appearanceStateProblem(locale)}><Dot tone="bad" /></State>
      </div>
    </Preview>
  </RowGroup>
);
