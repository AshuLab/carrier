import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import type { Catalog } from '../../core/host/catalog.ts';
import type { HostConnection } from '../../core/host/host.ts';
import type { NewSessionStore } from '../../core/new-session/new-session.ts';
import type { ProjectImages } from '../../core/projects/icon-images.ts';
import { foldersStore, otherRepositories, projectNameProblem, repositoriesStore } from '../../core/new-session/place-options.ts';

const nameProblems = { invalid: 'That name cannot be used.', taken: 'There is a folder with that name.' };

/** Where to work: a project, one of the host's folders, a repository of GitHub, a new project or none. */
export function PlacePicker({ host, catalog, images, store }: { host: HostConnection; catalog: Catalog; images: ProjectImages; store: NewSessionStore }) {
  const { projects, projectsRefused, offers, info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const repositories = useMemo(() => repositoriesStore(host), [host]);
  const folders = useMemo(() => foldersStore(host), [host]);
  const github = useSyncExternalStore(repositories.subscribe, repositories.state);
  const { listing, problem } = useSyncExternalStore(folders.subscribe, folders.state);
  useSyncExternalStore(images.subscribe, images.state);
  useEffect(() => void images.ask(projects), [images, projects]);
  const [name, setName] = useState('');
  const [nameProblem, setNameProblem] = useState('');

  const makeProject = async () => {
    const why = await projectNameProblem(host, info!.projectsFolder, name);
    setNameProblem(why ? nameProblems[why] : '');
    if (why === undefined) await store.chooseNewProject(name);
  };

  return (
    <fieldset>
      <legend>Where to work</legend>
      {offers?.scratch && <button onClick={store.chooseScratch}>Scratch</button>}
      {projectsRefused && <p role="alert">{projectsRefused.message}</p>}
      <ul>
        {projects.filter((project) => project.hidden !== true).map((project) => (
          <li key={project.path}>
            {images.find(project) && <img src={images.find(project)} alt="" width={16} height={16} />}
            <button disabled={project.status === 'notFound'} onClick={() => void store.chooseFolder(project.path)}>{project.name ?? project.path}</button> {project.repo ?? 'local'}
          </li>
        ))}
      </ul>
      <details>
        <summary>Open a folder</summary>
        <button onClick={() => void folders.open(listing?.path ?? '~')}>{listing ? 'Read again' : 'Home'}</button>
        {problem && <p role="alert">{problem.message}</p>}
        {listing && (
          <>
            <p>{listing.path} <button onClick={() => void store.chooseFolder(listing.path)}>Work here</button></p>
            {listing.parent && <button onClick={() => void folders.open(listing.parent!)}>Up</button>}
            <ul>
              {listing.entries.filter((entry) => entry.hidden === false).map((entry) => (
                <li key={entry.path}><button onClick={() => void folders.open(entry.path)}>{entry.name}</button> {entry.git && 'git'}</li>
              ))}
            </ul>
          </>
        )}
      </details>
      <details>
        <summary>Clone from GitHub</summary>
        <ul>
          {otherRepositories(github.repos, projects).map((repo) => (
            <li key={repo.name}><button onClick={() => void store.chooseRepo(repo.name)}>{repo.name}</button></li>
          ))}
        </ul>
        {github.problem && <p role="alert">{github.problem.message}</p>}
        {github.hasMore && <button disabled={github.loading} onClick={() => void repositories.loadMore()}>{github.page === 0 ? 'List' : 'More'}</button>}
      </details>
      <details>
        <summary>New project</summary>
        <input aria-label="Project name" value={name} onChange={(event) => setName(event.target.value)} />
        <button disabled={info === undefined || name === ''} onClick={() => void makeProject().catch((error: Error) => setNameProblem(error.message))}>Use</button>
        {nameProblem && <p role="alert">{nameProblem}</p>}
      </details>
    </fieldset>
  );
}
