import { useState } from 'react';
import { RefreshCwIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { SettingsProps } from '../settings-props.ts';

/** Asks GitHub now, for every repository Fleet watches. */
export function CheckNow({ epics, disabled }: Pick<SettingsProps, 'epics'> & { disabled?: boolean }) {
  const [isLooking, setLooking] = useState(false);
  const check = () => {
    setLooking(true);
    void epics.checkNow().finally(() => setLooking(false));
  };
  return <Button size="sm" variant="secondary" disabled={disabled || isLooking} title={copy.watchingCheckNowHelp(navigator.language)} onClick={check}><RefreshCwIcon />{copy.watchingCheckNow(navigator.language)}</Button>;
}
