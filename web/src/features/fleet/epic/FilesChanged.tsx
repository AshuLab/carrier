import { FileMark } from '@/components/FileMark';
import { FilesIcon } from '@/components/icons';
import { useMemo } from 'react';
import { EmptyLine, EmptyState } from '@/components/EmptyState';
import { FoldCard, FoldRow } from '@/components/FoldCard';
import { Problem } from '@/components/Notice';
import { Badge } from '@/components/ui/badge';
import type { EngineReplies } from '../../../connection/protocol.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { changedFiles, type FileSection } from '../../../core/fleet/epics/files.ts';
import { fileChange } from '../../../core/fleet/epics/readings.ts';
import type { EpicKey } from '../../../core/fleet/epics/rows.ts';
import type { Fleet } from '../../../core/fleet/fleet.ts';
import { ChangeList } from '../../files/ChangeList.tsx';
import { useResource } from '../../useResource.ts';

const locale = navigator.language;
const Lines = ({ added, removed }: { added: number; removed: number }) => <span className="tabular-nums"><span className="text-green-600 dark:text-green-400">+{added}</span> <span className="text-destructive">−{removed}</span></span>;
const fileWords = (count: number) => `${count} ${copy.epicsFileWord(locale, { count })}`;

/** The files each agent changed, and what changed in them. */
export function FilesChanged({ fleet, epic, files, refused }: { fleet: Fleet; epic: EpicKey; files?: EngineReplies['files']; refused?: string }) {
  if (files === undefined) return refused ? <Problem>{refused}</Problem> : <EmptyState isLoading title={copy.epicsLoadingTitle(locale)} line={copy.epicsLoadingLine(locale)} />;
  const { sections } = changedFiles(files);
  if (sections.length === 0) return <EmptyState icon={<FilesIcon />} title={copy.emptyNoFilesChangedTitle(locale)} line={copy.emptyNoFilesChangedLine(locale)} />;
  return (
    <div className="flex flex-col gap-3">
      {files.total && <p className="flex items-center gap-2 text-sm" title={copy.epicsFilesTotalHelp(locale)}><span className="flex-1 font-medium">{copy.epicsFilesTotal(locale)}</span><span className="text-muted-foreground">{fileWords(files.total.files)}</span><Lines {...files.total} /></p>}
      {sections.map((section) => (
        <FoldCard
          key={section.id} title={section.title} summary={fileWords(section.files.length)} time={<Lines {...section} />} startsOpen={section.working}
          accessory={<Badge variant={section.working ? 'warning' : 'success'}>{section.working ? copy.epicsFilesNotMerged(locale) : copy.epicsFilesMerged(locale)}</Badge>}
        >
          {section.files.length > 0 && section.files.map((file) => <ChangedFile key={file.path} {...{ fleet, epic, file }} section={section.id} />)}
        </FoldCard>
      ))}
      {files.truncated && <EmptyLine>{copy.epicsFileCut(locale)}</EmptyLine>}
    </div>
  );
}

function ChangedFile({ fleet, epic, section, file: { path, added, removed, clashes } }: { fleet: Fleet; epic: EpicKey; section: string; file: FileSection['files'][number] }) {
  return (
    <FoldRow icon={<FileMark path={path} />} title={<span className="font-mono text-xs">{path}</span>} summary={clashes.length > 0 && <span className="text-amber-600 dark:text-amber-500">{copy.epicsFileAlsoIn(locale, { sessions: clashes.join(', ') })}</span>} time={<Lines added={added} removed={removed} />}>
      <Change {...{ fleet, epic, section, path }} />
    </FoldRow>
  );
}

const notes = { binary: copy.epicsFileBinary(locale), 'too-big': copy.epicsFileTooBig(locale), 'no-changes': copy.epicsFileNoChanges(locale) };
function Change({ fleet, epic: { repo, issue }, section, path }: { fleet: Fleet; epic: EpicKey; section: string; path: string }) {
  const change = useMemo(() => fileChange(fleet, { repo, issue }, section, path), [fleet, repo, issue, section, path]);
  const { value, refused } = useResource(change);
  if (refused) return <Problem title={copy.epicsFileFailed(locale)}>{refused.message}</Problem>;
  if (value === undefined) return <EmptyLine isLoading>{copy.epicsFileLoading(locale)}</EmptyLine>;
  if (value.note || value.rows.length === 0) return <EmptyLine>{value.note ? notes[value.note] : copy.epicsFileNoPreview(locale)}</EmptyLine>;
  return <div className="flex max-h-120 flex-col rounded-md border"><ChangeList diff={{ ...value, note: null }} path={path} /></div>;
}
