import { CircleAlertIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Alert, AlertAction, AlertDescription, AlertTitle } from '@/components/ui/alert';

type Props = { title?: ReactNode; /** What can be done about it. */ action?: ReactNode; className?: string; children: ReactNode };

/** Something the person should know, over what it is about. */
export const Notice = ({ title, action, className, children, isProblem }: Props & { isProblem?: boolean }) => (
  <Alert variant={isProblem ? 'destructive' : 'default'} className={className}>
    {isProblem && <CircleAlertIcon />}
    {title && <AlertTitle>{title}</AlertTitle>}
    <AlertDescription className="wrap-anywhere whitespace-pre-wrap">{children}</AlertDescription>
    {action && <AlertAction className="flex gap-1">{action}</AlertAction>}
  </Alert>
);

/** What went wrong. The problem of one row is that row's `problem`. */
export const Problem = (props: Props) => <Notice {...props} isProblem />;
