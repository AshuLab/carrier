import type { DownloadQuestion } from '../../../../src/client/call/call.ts';

/** The models a call downloads, each with what it is for and its size, and where what is said goes. */
export function CallDownloads({ models, privacy }: Pick<DownloadQuestion, 'models' | 'privacy'>) {
  return (
    <div className="mt-3 flex flex-col gap-3 text-left">
      <ul className="divide-y rounded-lg bg-muted text-foreground">
        {models.map(({ name, use, size }) => (
          <li key={name} className="flex items-center justify-between gap-3 px-3 py-2">
            <div className="min-w-0"><div>{name}</div><div className="text-xs text-muted-foreground">{use}</div></div>
            <span className="shrink-0 text-muted-foreground tabular-nums">{size}</span>
          </li>
        ))}
      </ul>
      <p>{privacy}</p>
    </div>
  );
}
