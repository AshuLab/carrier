import { join } from 'node:path';
import { app } from 'electron';

/** The app's icon. One run from a clone has its own, as the Mac app does, to tell it from the installed one. */
export const iconPath = () => join(app.getAppPath(), 'assets', app.isPackaged ? 'icon.png' : 'icon-dev.png');
