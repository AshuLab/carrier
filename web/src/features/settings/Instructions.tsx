import { useEffect, useState } from 'react';
import { Row } from '@/components/Rows';
import { Textarea } from '@/components/ui/textarea';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
const LONGEST = 2000;

/** What the person asks of every session. It is saved when it is left; over the limit it is not, and the count says so. */
export function Instructions({ value, problem, save }: { value: string; problem?: string; save(text: string): void }) {
  const [text, setText] = useState(value);
  useEffect(() => setText(value), [value]);
  const isOver = text.length > LONGEST;
  return (
    <Row title={copy.sessionsSettingsInstructionsAdd(locale)} detail={copy.sessionsSettingsInstructionsDetail(locale)} problem={problem} below={(
      <div className="flex flex-col gap-1.5 text-xs text-muted-foreground">
        <Textarea aria-label={copy.sessionsSettingsInstructionsAdd(locale)} aria-invalid={isOver} placeholder={copy.sessionsSettingsInstructionsPlaceholder(locale)} className="h-32 resize-none text-foreground" value={text} onChange={({ target }) => setText(target.value)} onBlur={() => isOver || text === value || save(text)} />
        <p className="flex justify-between gap-2">
          <span role="status" className={isOver ? 'text-amber-700 dark:text-amber-400' : undefined}>{isOver ? copy.sessionsSettingsInstructionsTooLong(locale, { max: LONGEST }) : text !== '' && text === value && copy.sessionsSettingsInstructionsSaved(locale)}</span>
          <span className={isOver ? 'text-amber-700 tabular-nums dark:text-amber-400' : 'tabular-nums'}>{copy.sessionsSettingsInstructionsCount(locale, { used: text.length, max: LONGEST })}</span>
        </p>
      </div>
    )} />
  );
}
