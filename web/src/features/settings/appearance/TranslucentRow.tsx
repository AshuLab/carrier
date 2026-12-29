import { useId } from 'react';
import { Row } from '@/components/Rows';
import { Switch } from '@/components/ui/switch';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../../src/client/preferences/preferences.ts';
import { useReducedTransparency } from '../../look/useBackground.ts';
import { usePreferences } from '../preference-rows.tsx';

const locale = navigator.language;
/** With no choice of the person it is what the system says. */
export function TranslucentRow({ preferences }: { preferences: PreferencesStore }) {
  const id = useId();
  const isReduced = useReducedTransparency();
  const isOn = usePreferences(preferences)['appearance.translucent'] ?? isReduced === false;
  return <Row htmlFor={id} title={copy.appearanceTranslucent(locale)} detail={copy.appearanceTranslucentDetail(locale)}><Switch id={id} checked={isOn} onCheckedChange={(on) => preferences.set('appearance.translucent', on)} /></Row>;
}
