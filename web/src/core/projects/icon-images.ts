import type { ListedProject } from '../../../../src/client/connection/protocol.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';

type Named = Pick<ListedProject, 'path' | 'icon'>;
// a new picture has another name, so what is kept is never old
const keyOf = ({ path, icon }: Named) => `${path}\n${icon?.image}`;

/** The pictures of the projects of a host, each asked for the first time it is drawn. One that did not come is asked for again when the projects are. */
export function projectImages(host: HostConnection) {
  const { state, set, subscribe } = store<{ images: Record<string, string> }>({ images: {} });
  const asking = new Set<string>();
  return {
    state,
    subscribe,
    /** Its picture as an address to draw. */
    find: (project: Named): string | undefined => state().images[keyOf(project)],
    ask: async (projects: Named[]) => {
      await Promise.all(
        projects.map(async (project) => {
          const key = keyOf(project);
          if (project.icon?.image === undefined || key in state().images || asking.has(key)) return;
          asking.add(key);
          const image = await host.ask('getProjectIconImage', { path: project.path }).then((reply) => reply.image, () => null);
          asking.delete(key);
          if (image !== null) set({ images: { ...state().images, [key]: `data:${image.mime};base64,${image.data}` } });
        }),
      );
    },
  };
}
export type ProjectImages = ReturnType<typeof projectImages>;
