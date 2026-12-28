import { cn } from 'cn';
import { CircleAlertIcon, TriangleAlertIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Alert, AlertAction, AlertDescription, AlertTitle } from '@/components/ui/alert';

type Props = { title?: ReactNode; /** What it is about; what went wrong has its own. */ icon?: ReactNode; /** What can be done about it. */ action?: ReactNode; className?: string; children: ReactNode };

/** Something the person should know, over what it is about. */
export const Notice = ({ title, icon, action, className, children, isProblem }: Props & { isProblem?: boolean }) => (
  <Alert variant={isProblem ? 'destructive' : 'default'} className={cn(isProblem || 'border-transparent bg-amber-500/12 *:[svg]:text-amber-600 dark:*:[svg]:text-amber-400', action && 'grid-cols-[1fr_auto] gap-x-2 has-data-[slot=alert-action]:pr-2.5 has-[>svg]:grid-cols-[auto_1fr_auto]', className)}>
    {isProblem ? <CircleAlertIcon /> : icon ?? <TriangleAlertIcon />}
    {title && <AlertTitle>{title}</AlertTitle>}
    <AlertDescription className="wrap-anywhere whitespace-pre-wrap">{children}</AlertDescription>
    {action && <AlertAction className="static row-span-2 row-start-1 -col-end-1 flex gap-1 self-center">{action}</AlertAction>}
  </Alert>
);

/** What went wrong. The problem of one row is that row's `problem`. */
export const Problem = (props: Props) => <Notice {...props} isProblem />;
