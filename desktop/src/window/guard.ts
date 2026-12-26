import { shell, type Session, type WebContents } from 'electron';
import { placeOf } from './links.ts';

/** What the page may ask of the machine. */
const allowed = new Set(['notifications', 'clipboard-sanitized-write', 'speaker-selection']);
/** The microphone, never the camera. */
const mayUse = (permission: string, media: readonly (string | undefined)[]) => allowed.has(permission) || (permission === 'media' && media.length > 0 && media.every((kind) => kind === 'audio'));

export function guardSession(session: Session, page: string): void {
  session.setPermissionRequestHandler((_contents, permission, answer, details) => answer(mayUse(permission, 'mediaTypes' in details ? (details.mediaTypes ?? []) : []) && placeOf(details.requestingUrl, page) === 'page'));
  session.setPermissionCheckHandler((_contents, permission, origin, { mediaType }) => mayUse(permission, [mediaType]) && placeOf(origin, page) === 'page');
}

/** The window shows the page and nothing else, ever: whoever runs a script in it can drive the machine. */
export function guardContents(contents: WebContents, page: string): void {
  const openOutside = (address: string) => {
    if (placeOf(address, page) === 'browser') void shell.openExternal(address).catch(() => {}); // no browser: nothing opens
  };
  contents.setWindowOpenHandler(({ url }) => {
    openOutside(url);
    return { action: 'deny' };
  });
  contents.on('will-frame-navigate', (event) => {
    if (event.isMainFrame && placeOf(event.url, page) === 'page') return;
    event.preventDefault();
    if (event.isMainFrame) openOutside(event.url);
  });
  contents.on('will-attach-webview', (event) => event.preventDefault());
}
