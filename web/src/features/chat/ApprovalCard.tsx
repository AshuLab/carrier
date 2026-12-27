import { ChevronDownIcon, ShieldQuestionIcon } from '@/components/icons';
import { useState, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Card, CardAction, CardContent, CardDescription, CardFooter, CardHeader, CardTitle } from '@/components/ui/card';
import { Questionnaire, QuestionnaireActions, QuestionnaireChoice, QuestionnaireChoiceDescription, QuestionnaireChoices, QuestionnaireDescription, QuestionnaireInput, QuestionnaireItem, QuestionnaireNext, QuestionnairePrevious, QuestionnaireProgress, QuestionnaireSubmit, QuestionnaireTitle } from '@/components/ui/questionnaire';
import type { EventsReply } from '../../connection/protocol.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { answersOf } from './answers.ts';

const locale = navigator.language;
type Approval = EventsReply['approvals'][number];
type Props = { approval: Approval; /** How many more wait behind it. */ behind: number; answer(choiceId: string, answers?: Record<string, string>): Promise<unknown> };

/** What the agent asks before it goes on: whether it may use a tool, or questions of its own. */
export function ApprovalCard({ approval, behind, answer }: Props) {
  const [isSmall, setSmall] = useState(false);
  const [isAnswering, setAnswering] = useState(false);
  const say = (choiceId: string, answers?: Record<string, string>) => {
    setAnswering(true);
    void answer(choiceId, answers).finally(() => setAnswering(false)); // one that was refused can be answered again
  };
  const { questions, choices, tool, arg } = approval;
  const title = questions ? questions[0]!.question : tool === 'ExitPlanMode' ? copy.chatApprovalPlan(locale) : copy.chatApprovalAllow(locale, { tool: tool || copy.chatApprovalTheTool(locale) });
  const more = (
    <CardAction className="flex items-center gap-1 text-xs text-muted-foreground">
      {behind > 0 && copy.chatApprovalMoreWaiting(locale, { count: behind })}
      <Button variant="ghost" size="icon-xs" aria-label={copy.chatApprovalMinimize(locale)} title={copy.chatApprovalMinimize(locale)} onClick={() => setSmall(true)}><ChevronDownIcon /></Button>
    </CardAction>
  );
  if (isSmall) return <Button variant="outline" size="sm" className="self-center" aria-label={copy.chatApprovalShow(locale, { title })} onClick={() => setSmall(false)}><ShieldQuestionIcon className="text-amber-500" /><span className="max-w-96 truncate">{title}</span></Button>;
  if (questions) return <Questions questions={questions} more={more} disabled={isAnswering} send={(answers) => say('allow', answers)} skip={() => say('deny')} />;
  return (
    <Card size="sm" role="group" aria-label={copy.chatApprovalAllow(locale, { tool })}>
      <CardHeader>
        <CardTitle className="flex items-center gap-2"><ShieldQuestionIcon className="size-4 shrink-0 text-amber-500" />{title}</CardTitle>
        {more}
      </CardHeader>
      {arg && <CardContent><pre className="max-h-60 overflow-auto rounded-lg bg-muted p-3 font-mono text-xs whitespace-pre-wrap">{arg}</pre></CardContent>}
      <CardFooter className="flex-wrap gap-2">
        {choices.map(({ id, label, allow }, at) => <Button key={id} size="sm" variant={allow && at === choices.findIndex((one) => one.allow) ? 'default' : 'outline'} disabled={isAnswering} onClick={() => say(id)}>{label}</Button>)}
      </CardFooter>
    </Card>
  );
}

function Questions({ questions, more, disabled, send, skip }: { questions: NonNullable<Approval['questions']>; more: ReactNode; disabled: boolean; send(answers: Record<string, string>): void; skip(): void }) {
  return (
    <Card size="sm">
      <CardHeader><CardDescription>{questions.map(({ header }) => header).join(' · ')}</CardDescription>{more}</CardHeader>
      <CardContent>
        <Questionnaire
          items={questions.map((_, at) => ({ name: `${at}` }))}
          onSubmit={(event) => {
            event.preventDefault();
            send(answersOf(questions, new FormData(event.currentTarget)));
          }}
        >
          {questions.length > 1 && <QuestionnaireProgress />}
          {questions.map(({ question, options, multiSelect }, at) => (
            <QuestionnaireItem key={question} name={`${at}`} multiple={multiSelect}>
              <QuestionnaireTitle>{question}</QuestionnaireTitle>
              <QuestionnaireDescription>{multiSelect ? copy.chatQuestionChooseAny(locale) : copy.chatQuestionChooseOne(locale)}</QuestionnaireDescription>
              <QuestionnaireChoices>
                {options.map(({ label, description }) => (
                  <QuestionnaireChoice key={label} value={label}>{label}{description && <QuestionnaireChoiceDescription>{description}</QuestionnaireChoiceDescription>}</QuestionnaireChoice>
                ))}
                <QuestionnaireInput aria-label={copy.chatQuestionOwnAnswer(locale)} placeholder={copy.chatQuestionOther(locale)} />
              </QuestionnaireChoices>
            </QuestionnaireItem>
          ))}
          <QuestionnaireActions>
            <Button type="button" variant="ghost" size="sm" className="mr-auto" disabled={disabled} onClick={skip}>{copy.chatQuestionSkip(locale)}</Button>
            <QuestionnairePrevious>{copy.chatQuestionBack(locale)}</QuestionnairePrevious>
            <QuestionnaireNext>{copy.chatNext(locale)}</QuestionnaireNext>
            <QuestionnaireSubmit disabled={disabled}>{copy.chatSend(locale)}</QuestionnaireSubmit>
          </QuestionnaireActions>
        </Questionnaire>
      </CardContent>
    </Card>
  );
}
