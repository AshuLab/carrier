import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../core/copy/copy.generated.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { AccentChoice, SchemeChoice, ThemeChoice } from '../look/LookChoices.tsx';

const locale = navigator.language;

export const LookStep = ({ preferences }: { preferences: PreferencesStore }) => (
  <>
    <RowGroup>
      <Row title={copy.appearanceColorScheme(locale)}><SchemeChoice preferences={preferences} /></Row>
      <Row title={copy.onboardingAccent(locale)}><AccentChoice preferences={preferences} /></Row>
    </RowGroup>
    <RowGroup title={copy.pieceThemes(locale)} className="p-3"><ThemeChoice preferences={preferences} inRow /></RowGroup>
  </>
);
