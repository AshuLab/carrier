import { contextBridge, ipcRenderer, webUtils } from 'electron';
import type { DesktopBridge } from '../../../web/src/platform/desktop-bridge.ts';
import { channels, INSTALLED } from './channels.ts';

// The only thing of Electron the page sees: four functions, with none of its objects.
const bridge: DesktopBridge = {
  mac: process.platform === 'darwin',
  installed: process.argv.includes(INSTALLED),
  send: (command) => ipcRenderer.send(channels.command, command),
  ask: (question) => ipcRenderer.invoke(channels.question, question),
  pathOf: (file) => webUtils.getPathForFile(file),
  onPick: (listener) => void ipcRenderer.on(channels.picked, (_event, id: string) => listener(id)),
};
contextBridge.exposeInMainWorld('carrierDesktop', bridge);
