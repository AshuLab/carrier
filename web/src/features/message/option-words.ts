import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
const labels: Record<string, string> = { 'effort xhigh': copy.chatEffortExtraHigh(locale) };
const details: Record<string, string> = {
  'permissionMode default': copy.chatPermissionDefault(locale), 'permissionMode acceptEdits': copy.chatPermissionAcceptEdits(locale), 'permissionMode plan': copy.chatPermissionPlan(locale),
  'permissionMode auto': copy.chatPermissionAuto(locale), 'permissionMode dontAsk': copy.chatPermissionDontAsk(locale),
  'sandbox read-only': copy.chatSandboxReadOnly(locale), 'sandbox workspace-write': copy.chatSandboxWorkspaceWrite(locale),
  'effort low': copy.chatEffortDetailLow(locale), 'effort medium': copy.chatEffortDetailMedium(locale), 'effort high': copy.chatEffortDetailHigh(locale), 'effort xhigh': copy.chatEffortDetailExtraHigh(locale), 'effort max': copy.chatEffortDetailMax(locale),
};
/** Inside its segment, where several share the width of the menu. */
const shorts: Record<string, string> = {
  'effort ': copy.chatEffortDefault(locale), 'effort medium': copy.chatShortMedium(locale), 'effort xhigh': copy.chatShortExtraHigh(locale),
  'permissionMode plan': copy.chatShortPlan(locale), 'permissionMode default': copy.chatShortAsk(locale), 'permissionMode acceptEdits': copy.chatShortEdits(locale), 'permissionMode dontAsk': copy.chatShortDontAsk(locale),
  'approvalPolicy untrusted': copy.chatShortAsk(locale), 'approvalPolicy on-failure': copy.chatShortOnFailure(locale), 'approvalPolicy on-request': copy.chatShortAgentDecides(locale), 'approvalPolicy never': copy.chatShortNever(locale),
  'sandbox read-only': copy.chatShortReadOnly(locale), 'sandbox workspace-write': copy.chatShortWrite(locale),
};
type Value = { id: string; label: string; detail?: string };
/** What a value is called: a provider's own word begins with a capital. */
export const labelOf = (option: string, { id, label }: Value) => labels[`${option} ${id}`] ?? label.charAt(0).toUpperCase() + label.slice(1);
export const shortOf = (option: string, value: Value) => shorts[`${option} ${value.id}`] ?? labelOf(option, value);
/** What it does: in the provider's words, or in ours for the ones every provider shares. */
export const detailOf = (option: string, { id, detail }: Value): string | undefined => detail ?? details[`${option} ${id}`];
