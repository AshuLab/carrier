import {
  BellIcon, BookIcon, BotIcon, BoxIcon, BrainIcon, BriefcaseIcon, ChartBarIcon, CloudIcon, CpuIcon, FileCodeIcon, FlagIcon, FlameIcon, FlaskConicalIcon, GitBranchIcon, GlobeIcon, HammerIcon, HardDriveIcon, HeartIcon, HouseIcon,
  KeyboardIcon, KeyRoundIcon, LayersIcon, LeafIcon, MessageSquareIcon, MessagesSquareIcon, MonitorIcon, MoonIcon, PackageIcon, SendIcon, ServerIcon, ShieldCheckIcon, ShieldIcon, SparklesIcon, StarIcon, TerminalIcon, UserIcon, UsersIcon, WrenchIcon, ZapIcon,
  type Icon,
} from './icons.tsx';

/** What a project, a host or an account can be marked with, by the name each of them keeps. */
const marks: Record<string, Icon> = {
  bell: BellIcon, bolt: ZapIcon, book: BookIcon, brain: BrainIcon, branch: GitBranchIcon, briefcase: BriefcaseIcon, carrier: MessagesSquareIcon, chartBar: ChartBarIcon, chip: CpuIcon, cloud: CloudIcon, code: FileCodeIcon, cpu: CpuIcon, cube: BoxIcon,
  desktop: MonitorIcon, drive: HardDriveIcon, flag: FlagIcon, flame: FlameIcon, flask: FlaskConicalIcon, gitBranch: GitBranchIcon, globe: GlobeIcon, hammer: HammerIcon, harddrive: HardDriveIcon, heart: HeartIcon, home: HouseIcon, house: HouseIcon,
  key: KeyRoundIcon, keyboard: KeyboardIcon, leaf: LeafIcon, message: MessageSquareIcon, moon: MoonIcon, package: PackageIcon, paperplane: SendIcon, people: UsersIcon, person: UserIcon, robot: BotIcon, server: ServerIcon, shield: ShieldIcon,
  shieldCheck: ShieldCheckIcon, sparkles: SparklesIcon, stack: LayersIcon, star: StarIcon, terminal: TerminalIcon, tool: WrenchIcon, user: UserIcon, world: GlobeIcon,
};
export const markOf = (name: string | undefined): Icon | undefined => (name !== undefined && Object.hasOwn(marks, name) ? marks[name] : undefined);
