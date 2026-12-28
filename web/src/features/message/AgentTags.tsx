import type { Reference } from '../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { shownOptions } from '../../../../src/client/message/agent-options.ts';
import { referencesIn } from '../../../../src/client/message/composing.ts';
import { notRead, useAgentOptions } from '../useAgentOptions.ts';
import { OptionPick } from './OptionPick.tsx';

const locale = navigator.language;
type AgentTag = Extract<Reference, { kind: 'agent' }>;
type Props = { host: HostConnection; text: string; references: Reference[]; pick(reference: Reference): void };

/** The agents the message names with `@`, with the model and the reasoning each does its part with, for this message only. */
export function AgentTags({ host, text, references, pick }: Props) {
  return referencesIn(text, references).map((one) => one.kind === 'agent' && <Tag key={one.token} host={host} tag={one} pick={pick} />);
}

function Tag({ host, tag, pick }: { host: HostConnection; tag: AgentTag; pick(reference: Reference): void }) {
  const offered = useAgentOptions(host, tag.agent);
  const options = shownOptions(offered, { ...(tag.model && { model: tag.model }), ...(tag.effort && { effort: tag.effort }) }).filter(({ id }) => id === 'model' || id === 'effort');
  return (
    <div className="flex flex-wrap items-center gap-1 font-normal">
      <span className="truncate font-medium">{tag.token}</span>
      {options.length === 0 && <span role="status" className="text-xs">{offered === notRead ? copy.chatPickerLooking(locale) : copy.chatComposerNoneListed(locale, { agent: tag.agent })}</span>}
      {/* another model starts on its own level */}
      {options.map((option) => <OptionPick key={option.id} option={option} choose={(value) => pick(option.id === 'model' ? { kind: 'agent', token: tag.token, agent: tag.agent, model: value } : { ...tag, effort: value })} />)}
    </div>
  );
}
