import { RowGroup, Row } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../../src/client/preferences/preferences.ts';
import { useReducedTransparency } from '../../look/useBackground.ts';
import { SwitchRow, usePreferences } from '../preference-rows.tsx';
import { LayoutSketch } from './LayoutSketch.tsx';
import { Preview } from '../Preview.tsx';

const locale = navigator.language;
export function LayoutGroup({ preferences }: { preferences: PreferencesStore }) {
  const { 'appearance.cards': cards, 'appearance.cardBorder': border, 'appearance.glass': glass, 'appearance.sidebarSolid': solid } = usePreferences(preferences);
  const isReduced = useReducedTransparency();
  return (
    <RowGroup title={copy.appearanceLayout(locale)} note={isReduced && copy.appearanceGlassReduced(locale)}>
      <Preview><LayoutSketch {...{ cards, border, glass, solid }} /></Preview>
      <SwitchRow preferences={preferences} name="appearance.cards" title={copy.appearanceCards(locale)} detail={copy.appearanceCardsDetail(locale)} />
      <SwitchRow preferences={preferences} name="appearance.cardBorder" disabled={cards === false} title={copy.appearanceCardBorder(locale)} detail={cards ? copy.appearanceCardBorderDetail(locale) : copy.appearanceCardBorderOffDetail(locale)} />
      <Row title={copy.appearanceSurfaces(locale)} detail={copy.appearanceSurfacesDetail(locale)}>
        <Segmented label={copy.appearanceSurfaces(locale)} value={glass ? 'glass' : 'flat'} choices={[{ value: 'glass', words: copy.choiceSurfaceGlass(locale) }, { value: 'flat', words: copy.choiceSurfaceFlat(locale) }]} choose={(next) => preferences.set('appearance.glass', next === 'glass')} />
      </Row>
      <Row title={copy.appearanceSidebar(locale)} detail={copy.appearanceSidebarDetail(locale)}>
        <Segmented label={copy.appearanceSidebar(locale)} value={solid ? 'solid' : 'seeThrough'} choices={[{ value: 'seeThrough', words: copy.choiceSidebarSeeThrough(locale) }, { value: 'solid', words: copy.choiceSidebarSolid(locale) }]} choose={(next) => preferences.set('appearance.sidebarSolid', next === 'solid')} />
      </Row>
    </RowGroup>
  );
}
