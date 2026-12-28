import type { MachineReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
type Icon = NonNullable<MachineReplies['listHosts']['hosts'][number]['icon']>;
const icons: Record<Icon, string> = {
  carrier: copy.serversIconCarrier(locale), desktop: copy.serversIconDesktop(locale), keyboard: copy.serversIconKeyboard(locale), server: copy.serversIconServer(locale), stack: copy.serversIconStack(locale), chip: copy.serversIconChip(locale),
  drive: copy.serversIconDrive(locale), terminal: copy.serversIconTerminal(locale), home: copy.serversIconHome(locale), cloud: copy.serversIconCloud(locale), world: copy.serversIconWorld(locale), code: copy.serversIconCode(locale), book: copy.serversIconBook(locale),
  tool: copy.serversIconTool(locale), package: copy.serversIconPackage(locale), cube: copy.serversIconCube(locale), bolt: copy.serversIconBolt(locale), star: copy.serversIconStar(locale), flag: copy.serversIconFlag(locale), sparkles: copy.serversIconSparkles(locale),
  brain: copy.serversIconBrain(locale), robot: copy.serversIconRobot(locale), shield: copy.serversIconShield(locale), branch: copy.serversIconBranch(locale),
};
/** What another machine can be marked with, and how each is called. */
export const hostIcons = Object.entries(icons) as [Icon, string][];
