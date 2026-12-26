import type { EventsReply } from '../../connection/protocol.ts';

type Approval = EventsReply['approvals'][number];

/** What the agent asks before it goes on: a choice, or questions that are answered with it. */
export function ApprovalForm({ approval, answer }: { approval: Approval; answer(choiceId: string, answers?: Record<string, string>): void }) {
  const { questions } = approval;
  return (
    <form
      onSubmit={(event) => {
        event.preventDefault();
        const written = new FormData(event.currentTarget);
        const answers = (questions ?? []).map(({ question }, at): [string, string] => [question, written.getAll(`${at}`).map(String).filter(Boolean).join(', ')]);
        const choice = (event.nativeEvent as SubmitEvent).submitter?.getAttribute('value');
        if (choice) answer(choice, questions && choice === 'allow' ? Object.fromEntries(answers.filter(([, said]) => said !== '')) : undefined);
      }}
    >
      {approval.tool} {approval.arg}
      {questions?.map(({ question, header, options, multiSelect }, at) => (
        <fieldset key={question}>
          <legend>{header}: {question}</legend>
          {options.map(({ label, description }) => (
            <label key={label}><input type={multiSelect ? 'checkbox' : 'radio'} name={`${at}`} value={label} /> {label}: {description}</label>
          ))}
          <input name={`${at}`} aria-label={`Another answer to ${header}`} />
        </fieldset>
      ))}
      {approval.choices.map((choice) => <button key={choice.id} value={choice.id}>{choice.label}</button>)}
    </form>
  );
}
