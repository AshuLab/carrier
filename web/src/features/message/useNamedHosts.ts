import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { OTHER, useAsk } from '@/components/Ask';
import { toast } from '@/components/ui/toast';
import type { Reference } from '../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { referencesIn } from '../../../../src/client/message/composing.ts';
import type { Hosts } from '../../core/app/hosts.ts';
import { namedHosts, sendNaming, type Said } from '../../core/app/named-hosts.ts';

const locale = navigator.language;
type Written = { text: string; quote?: string; files: { id: string }[]; references: Reference[] };

/** The other hosts a box can name, and how a message that names one is sent: the person is asked first about a host the agents may not use yet. */
export function useNamedHosts(hosts: Hosts, on: string, box: { state(): Written }) {
  const { hosts: all } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const ask = useAsk();
  const [isTrying, setTrying] = useState(false);
  const isBusy = useRef(false);
  const isHere = useRef(true);
  useEffect(() => {
    isHere.current = true;
    return () => void (isHere.current = false);
  }, []);
  const server = all.find(({ id }) => id === on)?.record?.name ?? copy.serversThisMac(locale);

  const read = () => {
    const { text, quote, files, references } = box.state();
    const named = referencesIn(text, references);
    return { named: named.filter((one) => one.kind === 'host'), all: JSON.stringify([text, quote, files.map(({ id }) => id), named]) };
  };
  const question = async (host: string): Promise<Said> => {
    const said = await ask({ title: copy.chatHostAllowTitle(locale, { server, host }), detail: copy.chatHostAllowMessage(locale, { server, host }), action: copy.chatHostAllow(locale), other: copy.chatHostSendWithout(locale) });
    return said === undefined ? 'cancel' : said === OTHER ? 'without' : 'allow';
  };
  /** A message that names no host goes at once; with one, when `sendNaming` says so. */
  const send = async (deliver: () => void) => {
    if (isBusy.current) return;
    if (read().named.length === 0) return deliver();
    isBusy.current = true;
    setTrying(true);
    try {
      const missed = await sendNaming({ hosts, on, read, ask: question, isHere: () => isHere.current }, deliver);
      if (missed.length === 0) return;
      const names = new Intl.ListFormat(locale).format(missed.map(({ host }) => host));
      const reasons = missed.map(({ host, reason }) => (missed.length === 1 ? reason.message : `${host}: ${reason.message}`));
      toast.add({ type: 'error', title: copy.chatHostFailedTitle(locale, { server, host: names }), description: reasons.join(' · ') });
    } finally {
      isBusy.current = false;
      setTrying(false);
    }
  };
  return { hosts: namedHosts(all, on), isTrying, send };
}
