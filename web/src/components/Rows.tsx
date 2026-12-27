import { cn } from 'cn';
import type { ReactNode } from 'react';

/** A card of rows with its title over it and a note under it. */
export function RowGroup({ title, action, note, className, children }: { title?: ReactNode; /** At the end of the title. */ action?: ReactNode; note?: ReactNode; className?: string; children: ReactNode }) {
  return (
    <section className="flex flex-col gap-2">
      {(title || action) && <div className="flex min-h-7 items-center gap-2 px-1"><h2 className="flex-1 text-sm font-medium">{title}</h2>{action}</div>}
      <div className={cn('divide-y rounded-xl border bg-card text-card-foreground', className)}>{children}</div>
      {note && <p className="px-1 text-xs text-muted-foreground">{note}</p>}
    </section>
  );
}

/** What a row is, the line that explains it, and its control at the end. With `htmlFor` its words are the control's label. */
export function Row({ icon, title, detail, problem, htmlFor, children, below }: { icon?: ReactNode; title: ReactNode; detail?: ReactNode; problem?: string; htmlFor?: string; children?: ReactNode; below?: ReactNode }) {
  const Title = htmlFor ? 'label' : 'div';
  return (
    <div className="px-4 py-3 text-sm">
      <div className="flex min-h-7 items-center gap-3">
        {icon && <span aria-hidden className="flex size-8 shrink-0 items-center justify-center rounded-lg bg-muted text-muted-foreground [&_svg]:size-4">{icon}</span>}
        <div className="min-w-0 flex-1">
          <Title {...(htmlFor && { htmlFor })} className="block font-medium">{title}</Title>
          {detail && <div className="text-xs wrap-anywhere text-muted-foreground">{detail}</div>}
          {problem && <p role="alert" className="text-xs text-destructive">{problem}</p>}
        </div>
        {children && <div className="flex max-w-[60%] shrink-0 flex-wrap items-center justify-end gap-2">{children}</div>}
      </div>
      {below && <div className="mt-3">{below}</div>}
    </div>
  );
}
