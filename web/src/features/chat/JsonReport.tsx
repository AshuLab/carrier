import { CheckIcon, GitBranchIcon, GitPullRequestIcon, XIcon } from '@/components/icons';
import { WebLink } from '@/components/WebLink';
import { Badge } from '@/components/ui/badge';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Check, FieldValue, JsonMessage, SliceReport } from '../../core/chat/json-message.ts';
import { Markdown } from './Markdown.tsx';

const locale = navigator.language;
const tones = { good: 'success', warning: 'warning', stop: 'destructive' } as const;

const Mark = ({ on }: { on: boolean }) => (on ? <CheckIcon className="size-4 shrink-0 text-green-600 dark:text-green-400" /> : <XIcon className="size-4 shrink-0 text-destructive" />);
const Checks = ({ checks }: { checks: Check[] }) => <ul className="flex flex-col gap-1">{checks.map(({ name, passed }) => <li key={name} className="flex items-center gap-2"><Mark on={passed} /><span className="sr-only">{passed ? copy.chatYes(locale) : copy.chatNo(locale)}</span>{name}</li>)}</ul>;

/** A message of an agent that is one JSON object: the report of a slice as a card, any other as a list with labels. */
export function JsonReport({ message }: { message: JsonMessage }) {
  if (message.is === 'slice') return <Slice report={message} />;
  return (
    <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2 text-sm">
      {message.fields.map(({ label, value }) => <div key={label} className="contents"><dt className="text-xs leading-5 text-muted-foreground">{label}</dt><dd className="min-w-0 wrap-anywhere"><Value value={value} /></dd></div>)}
    </dl>
  );
}

function Slice({ report: { slice, outcome, tone, pull, branch, checks, note } }: { report: SliceReport }) {
  const title = typeof slice === 'number' ? copy.jsonMessageSliceNumber(locale, { number: String(slice) }) : slice && copy.jsonMessageSlice(locale, { slice });
  return (
    <div className="flex flex-col gap-2 text-sm">
      <div className="flex flex-wrap items-center gap-2">
        {title && <h4 className="font-semibold">{title}</h4>}
        <Badge variant={tones[tone]}>{outcome}</Badge>
        {pull && <WebLink asTag to={pull.url}><GitPullRequestIcon />{pull.number ? copy.jsonMessagePullRequestNumber(locale, { number: pull.number }) : copy.jsonMessagePullRequest(locale)}</WebLink>}
      </div>
      {branch && <Badge variant="outline" className="max-w-full font-mono"><GitBranchIcon /><span className="truncate">{branch}</span></Badge>}
      <p className="mt-1 text-xs font-medium text-muted-foreground">{copy.chatReportDefinitionOfDone(locale, { done: checks.filter(({ passed }) => passed).length, total: checks.length })}</p>
      <Checks checks={checks} />
      {note && <Markdown text={note} />}
    </div>
  );
}

function Value({ value }: { value: FieldValue }) {
  switch (value.is) {
    case 'flag': return <span className="flex items-center gap-1"><Mark on={value.on} />{value.on ? copy.chatYes(locale) : copy.chatNo(locale)}</span>;
    case 'number': return <span className="font-medium">{value.text}</span>;
    case 'text': return value.text;
    case 'code': return <code className="font-mono text-xs">{value.text}</code>;
    case 'link': return <WebLink asTag to={value.url}>{value.text}</WebLink>;
    case 'list': return <ul className="list-disc pl-4">{value.items.map((item, at) => <li key={at}>{item}</li>)}</ul>;
    case 'checks': return <Checks checks={value.checks} />;
  }
}
