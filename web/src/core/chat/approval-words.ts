import * as copy from '../../../../src/client/copy/copy.generated.ts';

/** What an agent asks for, in a sentence: its question, its plan or the tool it wants to use. */
export function approvalTitle({ questions, tool }: { questions?: { question: string }[]; tool?: string }, locale: string): string {
  if (questions?.[0]) return questions[0].question;
  return tool === 'ExitPlanMode' ? copy.chatApprovalPlan(locale) : copy.chatApprovalAllow(locale, { tool: tool || copy.chatApprovalTheTool(locale) });
}
