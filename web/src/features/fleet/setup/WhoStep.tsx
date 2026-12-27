import { cn } from 'cn';
import { CopyLine } from '@/components/CopyLine';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { Mode } from '../../../core/fleet/setup/draft.ts';
import type { StepProps } from './FleetSetupPage.tsx';

const locale = navigator.language;

/** Whether Fleet posts as the person or as bots. */
export function WhoStep({ facts, draft, setup, checkAgain }: StepProps) {
  const choices: { mode: Mode; title: string; detail: string }[] = [
    { mode: 'me', title: facts.login === undefined ? copy.fleetSetupMeTitleNoLogin(locale) : copy.fleetSetupMeTitle(locale, { login: facts.login }), detail: facts.login === undefined ? copy.fleetSetupMeNeedsLogin(locale) : copy.fleetSetupMeDetail(locale) },
    { mode: 'bots', title: copy.fleetSetupBotsTitle(locale), detail: copy.fleetSetupBotsDetail(locale) },
  ];
  return (
    <>
      <RadioGroup aria-label={copy.fleetSetupWhoTitle(locale)} value={draft.mode} onValueChange={(mode) => setup.chooseMode(mode as Mode)} className="grid gap-3 sm:grid-cols-2">
        {choices.map(({ mode, title, detail }) => (
          <label key={mode} className={cn('flex cursor-pointer items-start gap-3 rounded-xl border bg-card p-4 hover:bg-muted/50', draft.mode === mode && 'border-primary ring-1 ring-primary')}>
            <RadioGroupItem value={mode} className="mt-0.5" />
            <span className="min-w-0 text-sm"><span className="block truncate font-medium">{title}</span><span className="text-xs text-muted-foreground">{detail}</span></span>
          </label>
        ))}
      </RadioGroup>
      {draft.mode === 'me' && facts.login === undefined && <div className="flex items-center gap-2"><CopyLine text="gh auth login" />{checkAgain}</div>}
    </>
  );
}
