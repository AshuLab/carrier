<script setup lang="ts">
import { withBase } from 'vitepress'
</script>

<template>
  <div class="cards">
    <a class="tile half" :href="withBase('/mac/sessions/start/where-a-session-works')">
      <svg class="tree" viewBox="0 0 420 120" aria-hidden="true">
        <path d="M8 60H410M60 60C95 60 90 18 125 18H270M110 60C145 60 140 102 175 102H300" />
        <circle cx="60" cy="60" r="5" /><circle cx="110" cy="60" r="5" /><circle cx="270" cy="18" r="5" /><circle cx="300" cy="102" r="5" />
        <text x="284" y="23">fix/login</text><text x="314" y="107">feat/search</text><text x="378" y="50">main</text>
      </svg>
      <h3>A worktree for each session</h3>
      <p>Several agents work on one repo at the same time without touching each other's files, or yours.</p>
    </a>
    <a class="tile half" :href="withBase('/mac/conversation/steer/steer-a-turn')">
      <div class="talk" aria-hidden="true">
        <span class="step">Editing search.ts</span>
        <span class="bubble">Keep the old API too</span>
        <span class="step">Keeping the old API, adding the new one</span>
      </div>
      <h3>Steer it while it works</h3>
      <p>Your message goes into the running turn. The agent takes it in and does not stop what it is doing.</p>
    </a>
    <a class="tile" :href="withBase('/mac/sessions/branch-out/fork')">
      <div class="cut" aria-hidden="true"><span>Forked at turn 3</span></div>
      <h3>Fork a conversation</h3>
      <p>Go back to a good moment and try another way, with the first one still there.</p>
    </a>
    <a class="tile" :href="withBase('/mac/sessions/branch-out/switch-agent')">
      <div class="cut" aria-hidden="true"><span>Claude Code <b>→</b> Codex</span></div>
      <h3>Change agent midway</h3>
      <p>Another agent, account or model goes on in the same conversation.</p>
    </a>
    <a class="tile" :href="withBase('/mac/sessions/branch-out/hand-off')">
      <div class="box" aria-hidden="true"><mark>@Codex</mark> review this change</div>
      <h3>Hand over a task</h3>
      <p>Mention another agent and its answer comes back to the session that asked.</p>
    </a>
    <a class="tile half" :href="withBase('/mac/conversation/read/subagents-and-background')">
      <ul class="rows" aria-hidden="true">
        <li><span>Read the routes</span><em class="ok">Finished</em></li>
        <li><span>Look for missing tests</span><em>Running</em></li>
        <li><span>pnpm dev</span><em>Running</em></li>
      </ul>
      <h3>See the work behind the work</h3>
      <p>Open any subagent to read what it did, stop only that one, and keep an eye on the processes it left running.</p>
    </a>
    <a class="tile half" :href="withBase('/mac/sessions/organize/pin-snooze-archive')">
      <ul class="rows" aria-hidden="true">
        <li><span>This evening</span><em>6:00 PM</em></li>
        <li><span>Tomorrow</span><em>9:00 AM</em></li>
        <li><span>Next week</span><em>Monday</em></li>
      </ul>
      <h3>Snooze what can wait</h3>
      <p>Put a session off and it comes back by itself. Pin the ones you live in, archive the rest.</p>
    </a>
  </div>
</template>

<style scoped>
.tree { width: 100%; max-width: 420px; }
.tree path { fill: none; stroke: var(--vp-c-brand-3); stroke-width: 2.5; }
.tree circle { fill: var(--vp-c-brand-1); }
.tree text { fill: var(--vp-c-text-2); font: 12px var(--vp-font-family-mono); }
.talk { display: grid; gap: 10px; font-size: 14px; }
.step { color: var(--vp-c-text-2); }
.bubble { justify-self: end; padding: 8px 14px; border-radius: 16px 16px 4px 16px; background: var(--vp-c-brand-3); color: #fff; font-weight: 500; }
.cut { display: flex; align-items: center; gap: 10px; padding: 20px 0; font-size: 13px; font-weight: 600; white-space: nowrap; }
.cut::before, .cut::after { content: ''; flex: 1; height: 1px; background: var(--vp-c-divider); }
.cut span { padding: 7px 14px; border-radius: 999px; background: var(--vp-c-bg); }
.cut b { color: var(--vp-c-brand-1); }
.box { padding: 14px 16px; border-radius: 14px; background: var(--vp-c-bg); font-size: 14px; }
.box mark { padding: 2px 6px; border-radius: 6px; background: var(--vp-c-brand-soft); color: var(--vp-c-brand-1); font-weight: 600; }
.rows { display: grid; gap: 6px; font-size: 14px; }
.rows li { display: flex; justify-content: space-between; gap: 12px; padding: 7px 14px; border-radius: 10px; background: var(--vp-c-bg); }
.rows em { color: var(--vp-c-brand-1); font-style: normal; }
.rows .ok { color: var(--vp-c-success-1); }
</style>
