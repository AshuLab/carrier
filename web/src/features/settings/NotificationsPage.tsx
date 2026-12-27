import { useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Alert, AlertAction, AlertDescription, AlertTitle } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import * as copy from '../../core/copy/copy.generated.ts';
import { SelectRow, SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const two = (number: number) => String(number).padStart(2, '0');
const reminders = [{ value: 0, words: copy.notificationsReminderNever(locale) }, { value: 900, words: copy.notificationsReminderQuarterHour(locale) }, { value: 3600, words: copy.notificationsReminderHour(locale) }];

export function NotificationsPage({ preferences, platform, permission }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const [isAllowed, setAllowed] = useState(permission.mayNotify);
  const time = (name: 'notify.quietStart' | 'notify.quietEnd', title: string, detail: string) => (
    <Row title={title} detail={detail}>
      <Input type="time" aria-label={title} className="w-28" value={`${two(Math.floor(chosen[name] / 60))}:${two(chosen[name] % 60)}`} onChange={({ target }) => {
        const [hours, minutes] = target.value.split(':').map(Number);
        if (hours !== undefined && minutes !== undefined) preferences.set(name, hours * 60 + minutes); // a cleared field has none
      }} />
    </Row>
  );
  return (
    <>
      {isAllowed || (
        <Alert>
          <AlertTitle>{copy.permissionsNotificationsDeniedTitle(locale)}</AlertTitle>
          <AlertDescription>{copy.permissionsNotificationsDetail(locale)}</AlertDescription>
          <AlertAction><Button size="sm" variant="outline" onClick={() => void permission.askToNotify().then(setAllowed)}>{copy.notificationsAllow(locale)}</Button></AlertAction>
        </Alert>
      )}
      <RowGroup title={copy.notificationsGroupChat(locale)}>
        <SwitchRow preferences={preferences} name="notify.chatNeedsAttention" title={copy.notificationsNeedsAttention(locale)} detail={copy.notificationsChatNeedsAttentionDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.chatDone" title={copy.notificationsChatDone(locale)} detail={copy.notificationsChatDoneDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.chatFailed" title={copy.notificationsChatFailed(locale)} detail={copy.notificationsChatFailedDetail(locale)} />
      </RowGroup>
      <RowGroup title={copy.notificationsGroupCarrier(locale)}>
        <SwitchRow preferences={preferences} name="notify.needsYou" title={copy.notificationsNeedsAttention(locale)} detail={copy.notificationsNeedsAttentionDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.readyForTest" title={copy.notificationsReady(locale)} detail={copy.notificationsReadyDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.problem" title={copy.notificationsProblem(locale)} detail={copy.notificationsProblemDetail(locale)} />
      </RowGroup>
      <RowGroup title={copy.notificationsGroupDelivery(locale)}>
        <SwitchRow preferences={preferences} name="notify.onlyWhenAway" title={copy.notificationsOnlyAway(locale)} detail={copy.notificationsOnlyAwayDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.sound" title={copy.notificationsSound(locale)} detail={copy.notificationsSoundDetail(locale)} />
        {platform.menuBar && <SwitchRow preferences={preferences} name="notify.dockBadge" title={copy.notificationsDock(locale)} detail={copy.notificationsDockDetail(locale)} />}
        <SelectRow preferences={preferences} name="notify.reminder" title={copy.notificationsRemind(locale)} detail={copy.notificationsRemindDetail(locale)} choices={reminders} />
        <SwitchRow preferences={preferences} name="notify.quiet" title={copy.notificationsQuiet(locale)} detail={copy.notificationsQuietDetail(locale)} />
        {chosen['notify.quiet'] && time('notify.quietStart', copy.notificationsFrom(locale), copy.notificationsFromDetail(locale))}
        {chosen['notify.quiet'] && time('notify.quietEnd', copy.notificationsUntil(locale), copy.notificationsUntilDetail(locale))}
        {isAllowed && <Row title={copy.notificationsTest(locale)} detail={copy.notificationsSendTestDetail(locale)}><Button size="sm" variant="outline" onClick={permission.test}>{copy.notificationsSendTest(locale)}</Button></Row>}
      </RowGroup>
    </>
  );
}
