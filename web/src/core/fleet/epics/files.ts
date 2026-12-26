import type { EngineReplies } from '../../../connection/protocol.ts';

type Section = EngineReplies['files']['sections'][number];
export type FileSection = Omit<Section, 'files'> & { /** Its work is not merged yet. */ working: boolean; files: (Section['files'][number] & { /** The other work in progress that changes it too. */ clashes: string[] })[] };

/** The files each agent of an epic changed, with the ones two of them change at once. */
export function changedFiles({ sections }: EngineReplies['files']): { sections: FileSection[]; count: number } {
  const working = new Map(sections.filter(({ kind }) => kind !== 'merged').map(({ id, title }) => [id, title]));
  return {
    count: new Set(sections.flatMap(({ files }) => files.map(({ path }) => path))).size,
    sections: sections.map((section) => {
      const isWorking = working.has(section.id);
      const clashes = (ids: string[]) => (isWorking ? ids.flatMap((id) => working.get(id) ?? []) : []);
      return { ...section, working: isWorking, files: section.files.map((file) => ({ ...file, clashes: clashes(file.alsoIn) })) };
    }),
  };
}
