// Positive control. usage: [NO_TURN=1] node codex-thread-control.mjs <codexHome> <cwd> <outfile>
// Same account as codex-list-probe.mjs, but a thread is opened and a turn is started.
import { spawn } from 'node:child_process';
import { writeFileSync } from 'node:fs';
const [home, cwd, out] = process.argv.slice(2);
const p = spawn('codex', ['app-server'], { cwd, env: { ...process.env, CODEX_HOME: home }, stdio: ['pipe','pipe','pipe'] });
const lines = []; let buf = '';
p.stdout.on('data', d => { buf += d; let i; while ((i = buf.indexOf('\n')) >= 0) { lines.push(buf.slice(0,i)); buf = buf.slice(i+1); } });
const send = o => p.stdin.write(JSON.stringify(o) + '\n');
send({ id: 1, method: 'initialize', params: { clientInfo: { name: 'spike', version: '0' } } });
send({ method: 'initialized' });
send({ id: 2, method: 'thread/start', params: { cwd } });
setTimeout(() => {
  const t = lines.map(l => { try { return JSON.parse(l); } catch { return null; } }).find(m => m?.id === 2)?.result?.thread?.id;
  if (t && !process.env.NO_TURN) send({ id: 3, method: 'turn/start', params: { threadId: t, input: [{ type: 'text', text: 'hi' }] } });
}, 1500);
setTimeout(() => { writeFileSync(out, lines.join('\n')); p.kill(); }, 6000);
