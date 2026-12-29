import type { EventsReply } from '../../../../src/client/connection/protocol.ts';

type Questions = NonNullable<EventsReply['approvals'][number]['questions']>;

/** What was picked and written for each question, by its text; one left with nothing is not said. */
export const answersOf = (questions: Questions, form: FormData): Record<string, string> =>
  Object.fromEntries(questions.map(({ question }, at) => [question, form.getAll(`${at}`).map((said) => String(said).trim()).filter(Boolean).join(', ')]).filter(([, said]) => said !== ''));
