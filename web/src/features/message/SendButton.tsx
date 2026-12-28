import { ArrowUpIcon } from '@/components/icons';
import { InputGroupButton } from '@/components/ui/input-group';
import { Spinner } from '@/components/ui/spinner';

type Props = { /** What it does. */ label: string; /** Why it does nothing now. */ help?: string; /** It says what it does beside its arrow. */ hasWords?: boolean; isSending?: boolean; disabled: boolean };

/** What sends a message box: with nothing to send it is grey. */
export const SendButton = ({ label, help = label, hasWords, isSending, disabled }: Props) => (
  <InputGroupButton type="submit" variant="default" size={hasWords ? 'sm' : 'icon-sm'} className="disabled:bg-foreground/10 disabled:text-muted-foreground disabled:opacity-100" aria-label={label} title={help} disabled={disabled}>{isSending ? <Spinner /> : <ArrowUpIcon />}{hasWords && label}</InputGroupButton>
);
