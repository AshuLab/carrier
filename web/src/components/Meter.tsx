/** How much of something is used, from 0 to 1: `refilling` is the part the next reset gives back, drawn lighter. The number is beside it, in words. */
export const Meter = ({ solid, refilling = 0 }: { solid: number; refilling?: number }) => (
  <span aria-hidden className="flex h-1.5 min-w-12 flex-1 overflow-hidden rounded-full bg-muted">
    <span className="bg-primary" style={{ width: `${Math.min(solid, 1) * 100}%` }} /><span className="bg-primary/40" style={{ width: `${refilling * 100}%` }} />
  </span>
);
