// usage: [HOOKS_LIST=1] node codex-list-probe.mjs <codexHome> <cwd> <outfile> [extra codex args...]
import { spawn } from 'node:child_process';
const [home, cwd, out, ...extra] = process.argv.slice(2);
import { writeFileSync } from 'node:fs';
const p = spawn('codex', ['app-server', ...extra], { cwd, env: { ...process.env, CODEX_HOME: home }, stdio: ['pipe','pipe','pipe'] });
const lines = [];
let buf = '';
p.stdout.on('data', d => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { const l = buf.slice(0,i); buf = buf.slice(i+1); lines.push(l); } });
let err=''; p.stderr.on('data', d => err += d);
const send = o => p.stdin.write(JSON.stringify(o) + '\n');
const t0 = Date.now();
send({ id: 1, method: 'initialize', params: { clientInfo: { name: 'spike', version: '0' } } });
send({ method: 'initialized' });
send({ id: 2, method: 'skills/list', params: { cwds: [cwd] } });
if (process.env.HOOKS_LIST) send({ id: 3, method: 'hooks/list', params: { cwds: [cwd] } });
setTimeout(() => { writeFileSync(out, lines.join('\n') + '\n--- stderr\n' + err); p.kill(); console.log('ms', Date.now()-t0, 'lines', lines.length); }, 4000);
