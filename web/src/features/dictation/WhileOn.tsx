import type { ReactNode } from 'react';
import { PowerIcon } from '@/components/icons';
import { Notice } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import * as copy from '../../core/copy/copy.generated.ts';
import { usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';

const locale = navigator.language;

/** Settings that do nothing with Dictation off: they are seen and not touched, under the way to turn it on. */
export function WhileOn({ preferences, children }: Pick<SettingsProps, 'preferences'> & { children: ReactNode }) {
  const { 'dictation.enabled': isOn } = usePreferences(preferences);
  if (isOn) return children;
  return (
    <>
      <Notice icon={<PowerIcon />} className="border-transparent bg-foreground/5 *:[svg]:text-muted-foreground dark:*:[svg]:text-muted-foreground" action={<Button size="sm" variant="secondary" className="rounded-full" onClick={() => preferences.set('dictation.enabled', true)}>{copy.dictationTurnOn(locale)}</Button>}>{copy.dictationOffNotice(locale)}</Notice>
      <div inert className="flex flex-col gap-6 opacity-40">{children}</div>
    </>
  );
}
