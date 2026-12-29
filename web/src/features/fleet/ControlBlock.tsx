import { cn } from 'cn';
import { CircleAlertIcon, PauseIcon, PlayIcon, PowerIcon, RefreshCwIcon, SettingsIcon, SquareIcon, TriangleAlertIcon, ZapIcon, type Icon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Control, FleetButton } from './control-words.ts';
import type { FleetControls } from './useFleetControl.ts';

const locale = navigator.language;
const quiet = 'bg-muted text-muted-foreground';
const warns = 'bg-amber-500/15 text-amber-600 dark:text-amber-500';
const looks: Record<Control['is'], { Icon: Icon; color: string }> = {
  running: { Icon: ZapIcon, color: 'bg-blue-600/15 text-blue-600 dark:text-blue-400' }, idle: { Icon: ZapIcon, color: quiet }, connecting: { Icon: ZapIcon, color: quiet },
  paused: { Icon: PauseIcon, color: warns }, stopping: { Icon: SquareIcon, color: warns }, problem: { Icon: TriangleAlertIcon, color: warns },
  starting: { Icon: RefreshCwIcon, color: quiet }, failed: { Icon: CircleAlertIcon, color: 'bg-destructive/15 text-destructive' }, stopped: { Icon: PowerIcon, color: quiet },
};
const buttons: Record<FleetButton, { Icon: Icon; words: string; help?: string; isMain?: boolean }> = {
  checkNow: { Icon: RefreshCwIcon, words: copy.epicsToolbarCheckNow(locale), help: copy.epicsToolbarCheckGithub(locale) },
  pause: { Icon: PauseIcon, words: copy.lifecycleIntakePause(locale), help: copy.epicsToolbarPauseIntake(locale) },
  resume: { Icon: PlayIcon, words: copy.lifecycleIntakeResume(locale), help: copy.epicsToolbarResumeIntake(locale), isMain: true },
  stop: { Icon: SquareIcon, words: copy.epicsToolbarStop(locale), help: copy.epicsToolbarStopCarrier(locale) },
  stopNow: { Icon: SquareIcon, words: copy.stopChoiceNow(locale) },
  keepRunning: { Icon: PlayIcon, words: copy.fleetControlKeepRunning(locale), isMain: true },
  start: { Icon: PlayIcon, words: copy.lifecycleStart(locale), isMain: true },
  retry: { Icon: RefreshCwIcon, words: copy.updatesActionRetry(locale), isMain: true },
  settings: { Icon: SettingsIcon, words: copy.lifecycleOpenSettings(locale) },
};

/** How Fleet is, one sentence of it and its buttons, in the same place whatever it does. */
export function ControlBlock({ control: { is, title, line, buttons: shown }, isDisabled, press }: Pick<FleetControls, 'control' | 'isDisabled' | 'press'>) {
  const { Icon, color } = looks[is];
  return (
    <Card size="sm" className="flex-row flex-wrap items-center gap-4 p-4">
      <span aria-hidden className={cn('flex size-11 shrink-0 items-center justify-center rounded-xl [&_svg]:size-5', color)}><Icon className={cn(is === 'starting' && 'animate-spin motion-reduce:animate-none')} /></span>
      <div role={is === 'failed' ? 'alert' : undefined} className="flex min-w-48 flex-1 flex-col gap-0.5"><h2 className="text-lg leading-6 font-semibold">{title}</h2><p className="text-sm wrap-anywhere text-muted-foreground">{line}</p></div>
      <div className="flex flex-wrap items-center gap-2">
        {shown.map((button) => {
          const { Icon: Mark, words, help, isMain } = buttons[button];
          const isChecking = button === 'checkNow' && isDisabled(button);
          return <Button key={button} variant={isMain ? 'default' : 'outline'} title={help} disabled={isDisabled(button)} onClick={() => press(button)}><Mark className={cn(isChecking && 'animate-spin motion-reduce:animate-none')} />{words}</Button>;
        })}
      </div>
    </Card>
  );
}
