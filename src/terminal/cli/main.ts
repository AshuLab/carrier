#!/usr/bin/env node
// The entry point: read the command line, hand it to the command, turn a CliError into an exit code. Nothing else lives here.
import { resolve } from 'node:path';
import { carrierHome } from '../../config/places.ts';
import { extraReviewerOptionsOf, parseCli, usage } from './args.ts';
import { CliError } from './cli-error.ts';
import { configPathFor, loadConfigFile, noConfig } from './config-file.ts';

// Not console.*: once logging is installed that goes to the log file, and these are for the person at the terminal.
const fail = (code: number, ...lines: string[]): never => {
  process.stderr.write(`${lines.join('\n')}\n`);
  process.exit(code);
};

const cli = parseCli(process.argv.slice(2));
if (!cli.ok) fail(2, cli.message, '', usage());
else if (cli.flags.help) {
  process.stdout.write(`${usage()}\n`);
  process.exit(0);
} else if (cli.flags.version) {
  process.stdout.write(`${(await import('../../protocol/version.ts')).version}\n`); // the value both hellos carry
  process.exit(0);
} else {
  try {
    const configPath = configPathFor(cli.flags.config);
    const folder = carrierHome(); // the one read of CARRIER_HOME; everything below is handed it
    let exit: number | undefined;
    switch (cli.command) {
      case 'schema':
        (await import('./commands/schema.ts')).schemaCommand();
        break;
      case 'init':
        // `--config` chooses the file a running command reads; init makes the file, and `--out` says where
        if (cli.flags.config !== undefined) throw new CliError(2, 'carrier init takes no --config: it writes the config with --out <path> (default: the global file, see carrier --help)');
        exit = await (await import('./commands/init.ts')).initCommand(cli.flags, folder);
        break;
      case 'doctor':
        if (configPath === undefined) throw noConfig('Usage: carrier doctor --config <path>');
        exit = await (await import('./commands/doctor.ts')).doctorCommand(loadConfigFile(configPath, folder, false), folder, cli.flags.json === true);
        break;
      case 'start':
        if (configPath === undefined) throw noConfig('Usage: carrier start --config <path>');
        loadConfigFile(configPath, folder); // refuses a config the detached run would only fail on
        exit = await (await import('./commands/start.ts')).startCommand(folder, resolve(configPath));
        break;
      case 'status':
        exit = await (await import('./commands/status.ts')).statusCommand(folder);
        break;
      case 'watch':
        exit = await (await import('./commands/watch.ts')).watchCommand(folder);
        break;
      case 'stop':
      case 'pause':
      case 'resume':
      case 'check':
      case 'reload':
        exit = await (await import('./commands/control.ts')).controlCommand(cli.command, folder);
        break;
      case 'restart': {
        const extras = extraReviewerOptionsOf(cli.flags['extra-reviewer-option']); // checked when the line was parsed
        exit = await (await import('./commands/restart.ts')).restartCommand(folder, cli.target!, { author: cli.flags.author, reviewer: cli.flags.reviewer, lead: cli.flags.lead, extraReviewers: extras.ok ? extras.options : undefined, from: cli.flags.from as 'ship' | 'review' | 'fix' | undefined, extraRounds: cli.flags['extra-rounds'] === undefined ? undefined : Number(cli.flags['extra-rounds']) });
        break;
      }
      case 'recover':
        exit = await (await import('./commands/recover.ts')).recoverCommand(folder, cli.target!);
        break;
      case 'chat':
      case 'sessions-host':
      case 'audio-host':
      case 'call-host':
        // the sessions service, its client and the audio core run from the Carrier folder alone (ADR 0034), not from an engine config
        if (cli.flags.config !== undefined) throw new CliError(2, `carrier ${cli.command} takes no --config: it runs from the Carrier folder (CARRIER_HOME, else ~/.carrier)`);
        if (cli.command === 'chat') exit = await (await import('./commands/chat.ts')).chatCommand(cli.flags);
        else {
          process.title = `carrier-${cli.command}`; // what `ps` and Activity Monitor show instead of `node`
          if (cli.command === 'sessions-host') await (await import('./commands/sessions-host.ts')).sessionsHostCommand(); // runs until stopped
          else if (cli.command === 'call-host') await (await import('./commands/call-host.ts')).callHostCommand(folder); // runs until stopped
          else await (await import('./commands/audio-host.ts')).audioHostCommand(); // runs until stopped
        }
        break;
      case 'server':
        // like the sessions service, from the Carrier folder alone
        if (cli.flags.config !== undefined) throw new CliError(2, 'carrier server takes no --config: it runs from the Carrier folder (CARRIER_HOME, else ~/.carrier)');
        if (cli.action === 'start') exit = await (await import('./commands/server-control.ts')).serverStart(folder, cli.flags);
        else if (cli.action === 'stop') exit = await (await import('./commands/server-control.ts')).serverStop(folder);
        else if (cli.action === 'install') exit = await (await import('./commands/server-control.ts')).serverInstall(folder, cli.flags);
        else if (cli.action === 'uninstall') exit = await (await import('./commands/server-control.ts')).serverUninstall(folder);
        else if (cli.action === 'logs') exit = await (await import('./commands/server-logs.ts')).serverLogs(folder, cli.flags);
        else if (cli.action === 'status') exit = await (await import('./commands/server-report.ts')).serverStatus(folder, cli.flags);
        else if (cli.action === 'block') exit = (await import('./commands/server-access.ts')).serverBlock(folder, cli.device!);
        else if (cli.action === 'allow') exit = (await import('./commands/server-access.ts')).serverAllow(folder, cli.device!);
        else if (cli.action === 'new-token') exit = (await import('./commands/server-access.ts')).serverNewToken(folder);
        else {
          process.title = 'carrier-server'; // what `ps` and Activity Monitor show instead of `node`
          await (await import('./commands/server.ts')).serverCommand(folder, cli.flags); // runs until stopped
        }
        break;
      case 'web':
        if (cli.flags.config !== undefined) throw new CliError(2, 'carrier web takes no --config: it runs from the Carrier folder (CARRIER_HOME, else ~/.carrier)');
        process.title = 'carrier-web'; // what `ps` and Activity Monitor show instead of `node`
        exit = await (await import('./commands/web.ts')).webCommand(folder, cli.flags); // runs until stopped, unless one is running
        break;
      case 'usage':
        if (cli.flags.config !== undefined) throw new CliError(2, 'carrier usage takes no --config: it asks the sessions service, which runs from the Carrier folder (CARRIER_HOME, else ~/.carrier)');
        exit = await (await import('./commands/usage.ts')).usageCommand(cli.flags);
        break;
      case 'config':
        exit = await (await import('./commands/config.ts')).configCommand(folder);
        break;
      default:
        if (configPath === undefined) throw noConfig(usage(), '');
        process.title = 'carrier-engine'; // what `ps` and Activity Monitor show instead of `node`; the detached run of `carrier start` is this branch too
        await (await import('./commands/run.ts')).runCommand(loadConfigFile(configPath, folder), folder, () => loadConfigFile(configPath, folder)); // runs until Ctrl+C
    }
    if (exit !== undefined) process.exit(exit); // otherwise the command keeps the process alive (running), or has nothing left to do
  } catch (error) {
    if (error instanceof CliError) fail(error.code, ...error.lines);
    throw error;
  }
}
