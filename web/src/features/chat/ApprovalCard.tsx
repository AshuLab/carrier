import { cn } from 'cn';
import { ChevronDownIcon, ChevronUpIcon } from '@/components/icons';
import { useRef, useState, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Card, CardAction, CardContent, CardFooter, CardHeader, CardTitle } from '@/components/ui/card';
import { Questionnaire, QuestionnaireActions, QuestionnaireChoice, QuestionnaireChoiceDescription, QuestionnaireChoices, QuestionnaireDescription, QuestionnaireInput, QuestionnaireItem, QuestionnaireNext, QuestionnairePrevious, QuestionnaireProgress, QuestionnaireSubmit, QuestionnaireTitle } from '@/components/ui/questionnaire';
import type { EventsReply } from '../../connection/protocol.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { answersOf } from './answers.ts';
import { Code } from './Code.tsx';
import { useApprovalKeys } from './useApprovalKeys.ts';

const locale = navigator.language;
type Approval = EventsReply['approvals'][number];
type Props = { approval: Approval; /** How many more wait behind it. */ behind: number; /** Out of the way, in one line. */ isSmall: boolean; setSmall(isSmall: boolean): void; answer(choiceId: string, answers?: Record<string, string>): Promise<unknown> };

/** What the agent asks before it goes on: whether it may use a tool, or questions of its own. */
export function ApprovalCard({ approval, behind, isSmall, setSmall, answer }: Props) {
  const card = useRef<HTMLDivElement>(null);
  useApprovalKeys(card);
  const [isAnswering, setAnswering] = useState(false);
  const say = (choiceId: string, answers?: Record<string, string>) => {
    setAnswering(true);
    void answer(choiceId, answers).finally(() => setAnswering(false)); // one that was refused can be answered again
  };
  const { questions, choices, tool, arg } = approval;
  const title = questions ? questions[0]!.question : tool === 'ExitPlanMode' ? copy.chatApprovalPlan(locale) : copy.chatApprovalAllow(locale, { tool: tool || copy.chatApprovalTheTool(locale) });
  const waiting = behind > 0 ? copy.chatApprovalMoreWaiting(locale, { count: behind }) : undefined;
  const more = (
    <CardAction className="flex items-center gap-2 self-center text-[0.6875rem] text-muted-foreground">
      {waiting ?? (questions ? undefined : copy.sessionWaitingForYou(locale))}
      <Button variant="secondary" size="icon-xs" aria-label={copy.chatApprovalMinimize(locale)} title={copy.chatApprovalMinimize(locale)} onClick={() => setSmall(true)}><ChevronDownIcon /></Button>
    </CardAction>
  );
  if (isSmall) {
    return (
      <div ref={card}>
        <Button data-key="1" title="⌃1" variant="outline" className={cn('h-11 w-full justify-start gap-2.5 px-3', surface)} aria-label={copy.chatApprovalShow(locale, { title })} onClick={() => setSmall(false)}>
          <Mark isQuestion={questions !== undefined} className="size-5.5" />
          <span className="max-w-3/5 truncate font-semibold">{title}</span>
          <span className="min-w-0 flex-1 truncate text-left font-mono text-xs font-normal text-muted-foreground">{arg?.split('\n')[0]}</span>
          <span className="text-[0.6875rem] font-normal text-muted-foreground">{waiting}</span>
          <ChevronUpIcon className="text-muted-foreground" />
        </Button>
      </div>
    );
  }
  if (questions) return <div ref={card}><Questions questions={questions} more={more} disabled={isAnswering} send={(answers) => say('allow', answers)} skip={() => say('deny')} /></div>;
  const keyed = choices.map((choice, at) => ({ ...choice, at }));
  const button = ({ id, label, allow, at }: (typeof keyed)[number]) => (
    <Button key={id} data-key={at + 1} size="sm" variant={allow === false ? 'ghost' : at === 0 ? 'default' : 'secondary'} className={cn(allow === false && 'text-destructive hover:text-destructive')} disabled={isAnswering} onClick={() => say(id)}>
      {label}{at < 9 && <span aria-hidden className="opacity-55">⌃{at + 1}</span>}
    </Button>
  );
  return (
    <Card ref={card} size="sm" role="group" aria-label={copy.chatApprovalAllow(locale, { tool })} className={cn('gap-2.5', surface)}>
      <CardHeader className="items-center">
        <CardTitle className="flex items-center gap-2.5 font-semibold"><Mark />{title}</CardTitle>
        {more}
      </CardHeader>
      {arg && <CardContent className="max-h-[45vh] overflow-y-auto"><Code value={arg} language={/^bash$/i.test(tool) ? 'bash' : tool} /></CardContent>}
      <CardFooter className="flex-wrap gap-1.5 border-0 bg-transparent pt-0">
        {keyed.filter(({ allow }) => allow === false).map(button)}
        <span className="flex-1" />
        {keyed.filter(({ allow }) => allow).reverse().map(button)}
      </CardFooter>
    </Card>
  );
}

const surface = 'border-amber-500/30 ring-amber-500/30 bg-[color-mix(in_oklab,var(--card),var(--color-amber-500)_7%)]';
/** What waits for the person, in the color of it. */
const Mark = ({ isQuestion = false, className }: { isQuestion?: boolean; className?: string }) => <span aria-hidden className={cn('flex size-6.5 shrink-0 items-center justify-center rounded-md bg-amber-400 text-sm font-bold text-black', className)}>{isQuestion ? '?' : '!'}</span>;

function Questions({ questions, more, disabled, send, skip }: { questions: NonNullable<Approval['questions']>; more: ReactNode; disabled: boolean; send(answers: Record<string, string>): void; skip(): void }) {
  return (
    <Card size="sm" className={surface}>
      <CardContent className="relative">
        <Mark isQuestion className="absolute" />
        <div className="absolute top-0 right-3 z-10">{more}</div>
        <Questionnaire className="gap-3"
          items={questions.map((_, at) => ({ name: `${at}` }))}
          onSubmit={(event) => {
            event.preventDefault();
            send(answersOf(questions, new FormData(event.currentTarget)));
          }}
        >
          {questions.length > 1 && <QuestionnaireProgress className="absolute top-1 right-12 min-w-0" />}
          {questions.map(({ question, header, options, multiSelect }, at) => (
            <QuestionnaireItem key={question} name={`${at}`} multiple={multiSelect} className="gap-2">
              <QuestionnaireTitle className="pr-28 pl-9 text-sm font-semibold">{question}</QuestionnaireTitle>
              <QuestionnaireDescription className="-mt-1 pl-9 text-xs">{header} · {multiSelect ? copy.chatQuestionChooseAny(locale) : copy.chatQuestionChooseOne(locale)}</QuestionnaireDescription>
              <QuestionnaireChoices className="gap-0.5">
                {options.map(({ label, description }) => (
                  <QuestionnaireChoice key={label} value={label} className="min-h-0 border-0 px-1.5 py-2 font-medium dark:bg-transparent">{label}{description && <QuestionnaireChoiceDescription className="text-xs font-normal">{description}</QuestionnaireChoiceDescription>}</QuestionnaireChoice>
                ))}
                <QuestionnaireInput aria-label={copy.chatQuestionOwnAnswer(locale)} placeholder={copy.chatQuestionOther(locale)} />
              </QuestionnaireChoices>
            </QuestionnaireItem>
          ))}
          <QuestionnaireActions>
            <Button type="button" variant="ghost" size="sm" className="mr-auto" data-key="skip" title={copy.chatQuestionSkipHelp(locale)} disabled={disabled} onClick={skip}>{copy.chatQuestionSkip(locale)}</Button>
            <QuestionnairePrevious size="sm">{copy.chatQuestionBack(locale)}</QuestionnairePrevious>
            <QuestionnaireNext size="sm" title={copy.chatQuestionNextHelp(locale)}>{copy.chatNext(locale)}</QuestionnaireNext>
            <QuestionnaireSubmit size="sm" title={copy.chatQuestionSendHelp(locale)} disabled={disabled}>{copy.chatSend(locale)}</QuestionnaireSubmit>
          </QuestionnaireActions>
        </Questionnaire>
      </CardContent>
    </Card>
  );
}
