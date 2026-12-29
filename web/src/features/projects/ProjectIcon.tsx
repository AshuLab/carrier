import { useEffect, useSyncExternalStore, type ComponentProps } from 'react';
import { ProjectTile } from '@/components/ProjectTile';
import type { ListedProject } from '../../../../src/client/connection/protocol.ts';
import type { Host } from '../../core/app/hosts.ts';

type Props = Omit<ComponentProps<typeof ProjectTile>, 'icon' | 'image'> & { host: Host; /** Absent for a folder that is no project. */ project?: ListedProject };

/** A project of a host, with the picture that host keeps of it. */
export function ProjectIcon({ host: { images }, project, ...tile }: Props) {
  useSyncExternalStore(images.subscribe, images.state);
  useEffect(() => void (project && images.ask([project])), [images, project]);
  return <ProjectTile {...tile} icon={project?.icon} image={project && images.find(project)} />;
}
