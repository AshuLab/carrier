import { cn } from 'cn';

const dots = [0, 1, 2].flatMap((row) => [0, 1, 2].map((column) => ({ row, column, isBright: row === 1 || (row === 2 && column === 1) })));

/** Tailscale's own mark; quiet while it does not run. */
export const TailscaleMark = ({ isOff, className }: { isOff?: boolean; className?: string }) => (
  <svg aria-hidden viewBox="0 0 30 30" fill="currentColor" className={cn('size-5 text-foreground', className)}>{dots.map(({ row, column, isBright }) => <circle key={`${row}${column}`} cx={column * 10 + 5} cy={row * 10 + 5} r="3.6" opacity={isOff ? 0.25 : isBright ? 1 : 0.3} />)}</svg>
);
