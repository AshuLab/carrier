import { shell, type BrowserWindow, type BrowserWindowConstructorOptions, type Session, type WebContents } from 'electron';
import { FLOATING } from '../../../web/src/platform/desktop-bridge.ts';
import { placeOf } from './links.ts';

/** What the page may ask of the machine. */
const allowed = new Set(['notifications', 'clipboard-sanitized-write', 'speaker-selection']);
/** The microphone, never the camera. */
const mayUse = (permission: string, media: readonly (string | undefined)[]) => allowed.has(permission) || (permission === 'media' && media.length > 0 && media.every((kind) => kind === 'audio'));

export function guardSession(session: Session, page: string): void {
  session.setPermissionRequestHandler((_contents, permission, answer, details) => answer(details.isMainFrame && mayUse(permission, 'mediaTypes' in details ? (details.mediaTypes ?? []) : []) && placeOf(details.requestingUrl, page) === 'page'));
  session.setPermissionCheckHandler((_contents, permission, origin, { mediaType, isMainFrame }) => isMainFrame && mayUse(permission, [mediaType]) && placeOf(origin, page) === 'page');
}

/** The window shows the page and nothing else, ever, but for the HTML pages of the agents in frames of their own: whoever runs a script in it can drive the machine. The page may open one more, empty, which it draws itself. */
export function guardContents(contents: WebContents, page: string, floating?: { options: BrowserWindowConstructorOptions; take: (window: BrowserWindow) => void }): void {
  const openOutside = (address: string) => {
    if (placeOf(address, page) === 'browser') void shell.openExternal(address).catch(() => {}); // no browser: nothing opens
  };
  contents.setWindowOpenHandler(({ url, frameName }) => {
    if (floating && url === 'about:blank' && frameName === FLOATING) return { action: 'allow', overrideBrowserWindowOptions: floating.options };
    openOutside(url);
    return { action: 'deny' };
  });
  contents.on('did-create-window', (window) => {
    guardContents(window.webContents, page);
    floating?.take(window);
  });
  contents.on('will-frame-navigate', (event) => {
    if (event.isMainFrame ? placeOf(event.url, page) === 'page' : event.url === `${page}/frame`) return;
    event.preventDefault();
    if (event.isMainFrame) openOutside(event.url);
  });
  contents.on('will-attach-webview', (event) => event.preventDefault());
}
