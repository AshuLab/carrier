import { useState } from 'react';
import { Notice } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { clockWords } from '../../core/preferences/time.ts';
import { SelectRow, SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const halfHours = Array.from({ length: 48 }, (_, at) => at * 30);
const reminders = [{ value: 0, words: copy.notificationsReminderNever(locale) }, { value: 900, words: copy.notificationsReminderQuarterHour(locale) }, { value: 3600, words: copy.notificationsReminderHour(locale) }];

export function NotificationsPage({ preferences, platform, permission, open }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const [isAllowed, setAllowed] = useState(permission.mayNotify);
  /** Every half hour, and the saved time when it is none of them. */
  const time = (name: 'notify.quietStart' | 'notify.quietEnd', title: string, detail: string) => {
    const minutes = [...new Set([...halfHours, chosen[name]])].sort((one, other) => one - other);
    return <SelectRow preferences={preferences} name={name} disabled={chosen['notify.quiet'] === false} title={title} detail={detail} choices={minutes.map((at) => ({ value: at, words: clockWords(new Date().setHours(0, at, 0, 0), chosen, locale) }))} />;
  };
  return (
    <>
      {isAllowed || (platform.permissions ? (
        <Notice title={copy.permissionsNotificationsDeniedTitle(locale)} action={<Button size="sm" variant="secondary" onClick={() => open('permissions')}>{copy.permissionsOpen(locale)}</Button>}>{copy.permissionsNotificationsDeniedDetail(locale)}</Notice>
      ) : (
        <Notice title={copy.permissionsNotificationsDeniedTitle(locale)} action={<Button size="sm" variant="secondary" onClick={() => void permission.askToNotify().then(setAllowed)}>{copy.notificationsAllow(locale)}</Button>}>{copy.permissionsNotificationsDetail(locale)}</Notice>
      ))}
      <RowGroup title={copy.notificationsGroupCarrier(locale)}>
        <SwitchRow preferences={preferences} name="notify.needsYou" title={copy.notificationsNeedsAttention(locale)} detail={copy.notificationsNeedsAttentionDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.readyForTest" title={copy.notificationsReady(locale)} detail={copy.notificationsReadyDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.problem" title={copy.notificationsProblem(locale)} detail={copy.notificationsProblemDetail(locale)} />
      </RowGroup>
      <RowGroup title={copy.notificationsGroupChat(locale)}>
        <SwitchRow preferences={preferences} name="notify.chatNeedsAttention" title={copy.notificationsNeedsAttention(locale)} detail={copy.notificationsChatNeedsAttentionDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.chatDone" title={copy.notificationsChatDone(locale)} detail={copy.notificationsChatDoneDetail(locale)} />
        <SwitchRow preferences={preferences} name="notify.chatFailed" title={copy.notificationsChatFailed(locale)} detail={copy.notificationsChatFailedDetail(locale)} />
      </RowGroup>
      <RowGroup title={copy.notificationsGroupDelivery(locale)}>
        <SwitchRow preferences={preferences} name="notify.onlyWhenAway" title={copy.notificationsOnlyAway(locale)} detail={copy.notificationsOnlyAwayDetail(locale)} />
        {platform.menuBar && <SwitchRow preferences={preferences} name="notify.dockBadge" title={copy.notificationsDock(locale)} detail={copy.notificationsDockDetail(locale)} />}
        <SwitchRow preferences={preferences} name="notify.sound" title={copy.notificationsSound(locale)} detail={copy.notificationsSoundDetail(locale)} />
        <SelectRow preferences={preferences} name="notify.reminder" title={copy.notificationsRemind(locale)} detail={copy.notificationsRemindDetail(locale)} choices={reminders} />
        <SwitchRow preferences={preferences} name="notify.quiet" title={copy.notificationsQuiet(locale)} detail={copy.notificationsQuietDetail(locale)} />
        {time('notify.quietStart', copy.notificationsFrom(locale), copy.notificationsFromDetail(locale))}
        {time('notify.quietEnd', copy.notificationsUntil(locale), copy.notificationsUntilDetail(locale))}
        <Row title={copy.notificationsTest(locale)} detail={copy.notificationsSendTestDetail(locale)}><Button size="sm" variant="secondary" disabled={isAllowed === false} onClick={permission.test}>{copy.notificationsSendTest(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
