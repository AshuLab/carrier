import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { AccentChoice, SchemeChoice } from '../look/LookChoices.tsx';
import { ThemeGallery } from '../look/ThemeGallery.tsx';

const locale = navigator.language;

export const LookStep = ({ preferences }: { preferences: PreferencesStore }) => (
  <>
    <RowGroup>
      <Row title={copy.appearanceColorScheme(locale)}><SchemeChoice preferences={preferences} /></Row>
      <Row title={copy.onboardingAccent(locale)}><AccentChoice preferences={preferences} /></Row>
    </RowGroup>
    <RowGroup title={copy.pieceThemes(locale)}><ThemeGallery preferences={preferences} /></RowGroup>
  </>
);
