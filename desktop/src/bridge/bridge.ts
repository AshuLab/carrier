import { ipcMain, type IpcMainEvent, type IpcMainInvokeEvent, type WebContents } from 'electron';
import type { DesktopAnswers, DesktopCommand } from '../../../web/src/platform/desktop-bridge.ts';
import { channels } from './channels.ts';
import { desktopCommand, desktopQuestion } from './messages.ts';

export type Commands = { [Name in DesktopCommand['do']]: (command: Extract<DesktopCommand, { do: Name }>) => void };
export type Answers = { [Question in keyof DesktopAnswers]: () => DesktopAnswers[Question] | Promise<DesktopAnswers[Question]> };

/** Does what the page asks. Only the page of the window is heard, and only what the list has. */
export function openBridge(page: string, commands: Commands, answers: Answers) {
  let window: WebContents | undefined;
  const isPage = ({ sender, senderFrame }: IpcMainEvent | IpcMainInvokeEvent) => sender === window && senderFrame === sender.mainFrame && senderFrame.origin === page;
  ipcMain.on(channels.command, (event, message: unknown) => {
    const { data } = desktopCommand.safeParse(message);
    if (isPage(event) && data !== undefined) (commands[data.do] as (command: DesktopCommand) => void)(data);
  });
  ipcMain.handle(channels.question, (event, message: unknown) => {
    const { data } = desktopQuestion.safeParse(message);
    if (isPage(event) === false || data === undefined) throw new Error('Not a question of the page');
    return answers[data]();
  });
  return {
    listenTo: (contents: WebContents) => void (window = contents),
    pick: (id: string) => window?.isDestroyed() === false && window.send(channels.picked, id),
  };
}
