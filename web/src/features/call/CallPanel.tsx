import { useSyncExternalStore } from 'react';
import { phaseWords, type Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';

/** With no design yet: the voice call, and what its agent asks for. */
export function CallPanel({ calls, locale, open }: { calls: Calls; locale: string; /** Shows the conversation of a call. */ open(sessionId: string): void }) {
  const { phase, muted, request, caption, problem } = useSyncExternalStore(calls.subscribe, calls.state);
  if (calls.isAvailable === false) return <section aria-label="Call"><h2>Call</h2><p>There is no speech engine here yet.</p></section>;
  const mayDownload = (megabytes: number) => confirm(`${copy.callsDownloadTitle(locale)}\n\n${copy.callsDownloadMessage(locale, { size: `${megabytes} MB` })}`);
  const see = () => {
    const sessionId = calls.sessionId();
    if (sessionId !== undefined) open(sessionId);
  };
  return (
    <section aria-label="Call">
      <h2>Call</h2>
      <p role="status">{phaseWords({ phase, problem }, locale)}</p>
      {phase === 'off' ? <button onClick={() => void calls.start(mayDownload)}>{copy.callsCall(locale)}</button> : <button onClick={calls.hangUp}>{copy.callsHangUp(locale)}</button>}
      {['off', 'preparing', 'stopped'].includes(phase) || <button onClick={() => calls.setMuted(muted === false)}>{muted ? copy.callsUnmute(locale) : copy.callsMute(locale)}</button>}
      {caption && <p>{caption.about} {caption.text}</p>}
      {request && request.questions === undefined && (
        <p>
          {request.tool} {request.arg} <button onClick={() => void calls.answer(false).catch(() => {})}>{copy.callsReject(locale)}</button> <button onClick={() => void calls.answer(true).catch(() => {})}>{copy.callsAllow(locale)}</button>
        </p>
      )}
      <button onClick={see}>{copy.callsSeeConversation(locale)}</button>
    </section>
  );
}
