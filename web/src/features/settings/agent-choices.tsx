import { AccountMark } from '@/components/AccountMark';
import type { Choice } from '@/components/ChoiceSelect';
import type { CatalogState } from '../../core/host/catalog.ts';

type Offers = CatalogState['offers'];
/** The accounts of a machine with their marks, to choose among them. */
export const accountChoices = (offers: Offers): Choice<string>[] => (offers?.accounts ?? []).map((account) => ({ value: account.name, words: account.displayName ?? account.name, disabled: !account.found, mark: <AccountMark account={account} /> }));
/** The same of the agents of a session, each with the mark of its account. */
export const agentChoices = (offers: Offers): Choice<string>[] => (offers?.agents ?? []).map(({ name, account, harness, found }) => ({ value: name, words: name, disabled: !found, mark: <AccountMark account={{ name, harness, ...offers?.accounts.find((one) => one.name === account) }} /> }));
