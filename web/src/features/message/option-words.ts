import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;
const labels: Record<string, string> = { 'effort xhigh': copy.chatEffortExtraHigh(locale) };
const details: Record<string, string> = {
  'permissionMode default': copy.chatPermissionDefault(locale), 'permissionMode acceptEdits': copy.chatPermissionAcceptEdits(locale), 'permissionMode plan': copy.chatPermissionPlan(locale),
  'permissionMode auto': copy.chatPermissionAuto(locale), 'permissionMode dontAsk': copy.chatPermissionDontAsk(locale),
  'sandbox read-only': copy.chatSandboxReadOnly(locale), 'sandbox workspace-write': copy.chatSandboxWorkspaceWrite(locale),
  'effort low': copy.chatEffortDetailLow(locale), 'effort medium': copy.chatEffortDetailMedium(locale), 'effort high': copy.chatEffortDetailHigh(locale), 'effort xhigh': copy.chatEffortDetailExtraHigh(locale), 'effort max': copy.chatEffortDetailMax(locale),
};
/** What a value every provider shares is called, and what it does. */
export const labelOf = (option: string, { id, label }: { id: string; label: string }) => labels[`${option} ${id}`] ?? label;
export const detailOf = (option: string, value: string): string | undefined => details[`${option} ${value}`];
