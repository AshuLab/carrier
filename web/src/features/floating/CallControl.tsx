import { useSyncExternalStore, type CSSProperties } from 'react';
import { phaseWords, type Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';

type Props = { calls: Calls; locale: string; showsWords: boolean; /** Until the next call. */ hide: () => void; openCall: () => void };
const buttons = { WebkitAppRegion: 'no-drag' } as CSSProperties;

/** With no design yet: the call over the other apps. */
export function CallControl({ calls, locale, showsWords, hide, openCall }: Props) {
  const { phase, muted, request, caption, problem } = useSyncExternalStore(calls.subscribe, calls.state);
  const answer = (allow: boolean) => void calls.answer(allow).catch(() => {}); // what it asks for stays
  return (
    <div>
      <span role="status">{phaseWords({ phase, problem }, locale)}</span>
      {showsWords && caption && <p>{caption.text}</p>}
      {request && <p>{request.tool} {request.arg}</p>}
      <span style={buttons}>
        {request && request.questions === undefined && <><button onClick={() => answer(false)}>{copy.callsReject(locale)}</button><button onClick={() => answer(true)}>{copy.callsAllow(locale)}</button></>}
        {['preparing', 'stopped'].includes(phase) || <button onClick={() => calls.setMuted(muted === false)}>{muted ? copy.callsUnmute(locale) : copy.callsMute(locale)}</button>}
        <button onClick={calls.hangUp}>{copy.callsHangUp(locale)}</button>
        <button onClick={openCall}>{copy.callsSeeConversation(locale)}</button>
        <button onClick={hide}>{copy.callsWidgetHide(locale)}</button>
      </span>
    </div>
  );
}
