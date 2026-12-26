<script setup lang="ts">
import { useData, withBase } from 'vitepress'
import FleetRun from './FleetRun.vue'
import HomeShot from './HomeShot.vue'
import HomeTour from './HomeTour.vue'

const { theme } = useData()

const sessions = [
  { title: 'A worktree for each one', text: 'Several agents work on one repo and never touch each other’s files, or yours.', link: '/mac/sessions/start/where-a-session-works' },
  { title: 'Steer it while it works', text: 'Your message goes into the running turn, without stopping it.', link: '/mac/conversation/steer/steer-a-turn' },
  { title: 'Fork a conversation', text: 'Go back to a good moment and try another way. The first one stays.', link: '/mac/sessions/branch-out/fork' },
  { title: 'Change agent midway', text: 'Another agent, account or model goes on in the same conversation.', link: '/mac/sessions/branch-out/switch-agent' },
  { title: 'Hand over a task', text: 'Mention another agent, and its answer comes back to the one that asked.', link: '/mac/sessions/branch-out/hand-off' },
  { title: 'Snooze what can wait', text: 'Put a session off and it comes back by itself, when you said.', link: '/mac/sessions/organize/pin-snooze-archive' },
]

const terminal = [
  { title: 'Every command is a block', text: 'Copy its output, run it again, see how long it took or that it failed.' },
  { title: 'Split it, or keep tabs', text: 'The server beside the tests. Drag a pane to move it, zoom into one.' },
  { title: 'Under the conversation, too', text: 'Open a drawer in the folder where that agent works.' },
  { title: 'Set up once', text: 'Save a group of terminals with its commands, and open it in one go.' },
]

const more = [
  { title: 'Projects', text: 'Clone, create and clean up repos, worktrees and branches.', link: '/mac/projects/' },
  { title: 'Dictation', text: 'Speak instead of typing, in Carrier or in any app.', link: '/mac/dictation/in-carrier' },
  { title: 'Accounts and local models', text: 'Several accounts per tool, plus LM Studio and Ollama.', link: '/server/agents/connect-your-agents' },
]

const fleet = [
  { title: 'More than one reviewer', text: 'Up to four review in parallel, each with its own model and focus. A lead reviewer can have the last word.', link: '/fleet/roles/reviewers' },
  { title: 'Out of tokens? It moves on', text: 'Give a role a second account or model, and it takes over when the first one runs out.', link: '/fleet/roles/failover' },
  { title: 'Several epics at once', text: 'You set how many run together, how many review rounds they get and when to stop.', link: '/fleet/run-it/limits-and-behavior' },
  { title: 'Small issues too', text: 'Label one carrier:triage and it goes to a pull request, or stops and asks you to decide.', link: '/fleet/how-it-works/triage' },
  { title: 'Your way of working', text: 'Give each role a persona and its own skills, and different roles to each repo.', link: '/fleet/roles/roles-overview' },
  { title: 'Watch it, or walk away', text: 'Follow every stage, finding and line of output live. A restart picks up where it left.', link: '/fleet/run-it/follow-an-epic' },
]

const different = [
  { title: 'Reviewed before it reaches you', text: 'The agent that wrote the change is not the one that approves it. You open a pull request that has already been argued over.' },
  { title: 'The last word is yours', text: 'Fleet stops at “ready for test”. It never merges the final pull request.' },
  { title: 'Made for the Mac and the iPhone', text: 'Native apps in Swift, not a web page in a window, with a terminal of its own.' },
  { title: 'Straight to your machines', text: 'No Carrier account and no server of ours in between. Your phone reaches your Mac over your own Tailscale network.' },
]

const faq = [
  { q: 'Which agents does it run?', a: 'Claude Code, Codex and Antigravity, with the plan or key you already have. Local models work too, through LM Studio and Ollama.', link: '/server/agents/connect-your-agents', more: 'Connect your agents' },
  { q: 'Does my code leave my machine?', a: 'Only where your agents send it. Repos, sessions and history stay on your computers, and what a model reads goes to the provider you chose.', link: '/server/reference/privacy-and-data', more: 'Privacy and data' },
  { q: 'Do I have to use Fleet?', a: 'No. Sessions and the terminal work on their own. Fleet is there for when you want to hand over a whole piece of work on GitHub.', link: '/fleet/start/what-is-fleet', more: 'What is Fleet' },
  { q: 'What if the two agents never agree?', a: 'You set how many review rounds they get. When they run out, Fleet stops and tells you why.', link: '/fleet/run-it/when-an-epic-stops', more: 'When an epic stops' },
  { q: 'What does it cost?', a: 'Carrier is free and open source, under the MIT license. You pay your agents’ providers as you do today.', link: '/mac/get-started/install', more: 'Install it' },
]
</script>

<template>
  <div class="landing">
    <HomeTour />

    <section class="fleet">
      <div class="inner fleet-top">
        <div>
          <h2>More agents, more code to review. Give that to an agent, too.</h2>
          <p class="lead">Label an epic on GitHub and walk away. One agent builds it and another reviews it, each able to sign as its own bot. They go back and forth until it is ready for you to test, or until they need you.</p>
          <a class="button light" :href="withBase('/fleet/start/what-is-fleet')">See how Fleet works</a>
        </div>
        <FleetRun />
      </div>
      <div class="inner">
        <img class="fleet-shot" :src="withBase('/home-mac-fleet.webp')" alt="Carrier for Mac, Fleet: what waits for you, the epics that run with their agents, and the ones that come next" width="1240" height="780" loading="lazy" />
      </div>
      <div class="inner fleet-cards">
        <a v-for="item in fleet" :key="item.title" :href="withBase(item.link)"><h3>{{ item.title }}</h3><p>{{ item.text }}</p></a>
      </div>
    </section>

    <section class="inner">
      <div class="intro">
        <h2>Want to be there? <span>Take the wheel.</span></h2>
        <p class="lead">Talk to Claude Code, Codex or Antigravity in one window. Read what changed beside the conversation, and answer the moment one needs you.</p>
      </div>
      <img class="shot" :src="withBase('/home-mac-files.webp')" alt="Carrier for Mac: the list of sessions, a conversation that asks to run a command, and the changes of a file beside it" width="1440" height="800" loading="lazy" />
      <div class="points three">
        <a v-for="item in sessions" :key="item.title" :href="withBase(item.link)"><h3>{{ item.title }}</h3><p>{{ item.text }}</p></a>
      </div>
    </section>

    <section class="inner beside">
      <div>
        <h2>A real terminal, <span>right where the agents are.</span></h2>
        <ul class="points">
          <li v-for="item in terminal" :key="item.title"><h3>{{ item.title }}</h3><p>{{ item.text }}</p></li>
        </ul>
        <a class="button" :href="withBase('/mac/terminal/')">Explore the terminal</a>
      </div>
      <img class="shot" :src="withBase('/home-terminal-panes.webp')" alt="Two panes of Carrier’s terminal: tests that pass, each command in its own block, beside a server that runs" width="750" height="520" loading="lazy" />
    </section>

    <section class="inner devices">
      <h2>Leave the desk. <span>Keep the conversation.</span></h2>
      <p class="lead">A native app for iPhone and iPad, connected to your own machines over Tailscale.</p>
      <HomeShot />
      <a class="button" :href="withBase('/iphone/')">Carrier for iPhone and iPad</a>
    </section>

    <section class="inner">
      <h2>Everything around the agent, too</h2>
      <div class="cards">
        <a class="tile usage" :href="withBase('/mac/usage/')">
          <div><h3>Know what is left</h3>
          <p>The limits of each account, live, before one runs out in the middle of a task.</p></div>
          <img :src="withBase('/home-usage-limits.webp')" alt="The limits of Claude, Codex and Antigravity in Carrier, for five hours and for the week" width="1061" height="223" loading="lazy" />
        </a>
        <a class="tile" :href="withBase('/mac/calls/')">
          <div class="wave" aria-hidden="true"><i v-for="n in 28" :key="n" :style="{ '--n': n, height: `${18 + ((n * 37) % 70)}%` }" /></div>
          <h3>Call your agents</h3>
          <p>Ask out loud how your sessions are going, hear when one ends, and answer it. Your voice is understood on your Mac.</p>
        </a>
        <a class="tile" :href="withBase('/server/')">
          <ul class="hosts" aria-hidden="true"><li>MacBook Pro<em>6 sessions</em></li><li>Mac Studio<em>2 sessions</em></li><li>Linux box<em>2 sessions</em></li></ul>
          <h3>Every machine in one list</h3>
          <p>Add another Mac or a Linux box and see all their sessions together.</p>
        </a>
      </div>
      <ul class="list">
        <li v-for="item in more" :key="item.title">
          <a :href="withBase(item.link)"><strong>{{ item.title }}</strong><span>{{ item.text }}</span></a>
        </li>
      </ul>
    </section>

    <section class="inner">
      <h2>What makes Carrier different</h2>
      <p class="lead">Running many agents at once is the easy part. Carrier is built around what comes after: trusting what they made.</p>
      <dl class="different">
        <div v-for="item in different" :key="item.title"><dt>{{ item.title }}</dt><dd>{{ item.text }}</dd></div>
      </dl>
    </section>

    <section class="inner faq">
      <h2>Questions</h2>
      <div>
        <details v-for="item in faq" :key="item.q">
          <summary>{{ item.q }}</summary>
          <p>{{ item.a }} <a :href="withBase(item.link)">{{ item.more }}</a></p>
        </details>
      </div>
    </section>

    <section class="inner install">
      <h2>Hand over the work. Keep the decision.</h2>
      <code class="brew">brew install --cask ashulab/tap/carrier</code>
      <p class="buttons">
        <a class="button brand" href="https://github.com/AshuLab/carrier/releases/latest">Download {{ theme.appVersion }} for Mac</a>
        <a class="button" :href="withBase('/mac/get-started/install')">Installation guide</a>
      </p>
      <p class="small">
        Needs macOS 26 or later and at least one agent installed and logged in.
        Carrier is early (0.x): agents run with your permissions and no isolation, so read <a :href="withBase('/server/reference/security')">Security</a> first.
      </p>
    </section>
  </div>
</template>

<style>
.landing {
  padding-top: 48px;

  .inner { max-width: 1152px; margin-inline: auto; padding: 0 24px; }
  section { margin-top: 128px; }
  h2 { max-width: 20ch; font-size: clamp(32px, 5vw, 56px); font-weight: 700; line-height: 1.06; letter-spacing: -0.03em; text-wrap: balance; }
  h2 span { display: block; color: var(--vp-c-text-3); }
  h3 { font-size: 19px; font-weight: 650; letter-spacing: -0.01em; }
  .lead { max-width: 58ch; margin-top: 20px; color: var(--vp-c-text-2); font-size: 18px; line-height: 1.6; text-wrap: pretty; }
  .button { display: inline-block; padding: 11px 22px; border-radius: 999px; background: var(--vp-c-default-soft); font-size: 15px; font-weight: 600; transition: background-color 0.2s; }
  .button:hover { background: var(--vp-c-default-3); }
  .button.brand { background: var(--vp-button-brand-bg); color: #fff; }
  .button.brand:hover { background: var(--vp-c-brand-2); }
  .button.light { margin-top: 32px; background: #fff; color: #24104f; }
  .button.light:hover { background: #e6dcff; }
  a:focus-visible { outline: 2px solid var(--vp-c-brand-1); outline-offset: 3px; }

  .fleet { padding: 96px 0; background: #37187a; color: #fff; }
  .fleet-top { display: grid; gap: 48px; align-items: center; }
  .fleet-cards { display: grid; gap: 12px; margin-top: 32px; }
  .fleet-cards a { padding: 24px; border-radius: 20px; background: rgb(255 255 255 / 0.09); transition: background-color 0.2s; }
  .fleet-cards a:hover { background: rgb(255 255 255 / 0.16); }
  .fleet-cards p { margin-top: 6px; color: #ddd0ff; font-size: 15px; line-height: 1.55; }
  .fleet-shot { width: 100%; height: auto; margin-top: 72px; border-radius: clamp(8px, 1.4vw, 18px); box-shadow: 0 30px 70px -20px rgb(0 0 0 / 0.6); }
  .fleet .lead { color: #ddd0ff; }
  .fleet a:focus-visible { outline-color: #fff; }

  .devices { text-align: center; }
  .devices h2, .devices .lead, .install h2 { margin-inline: auto; }

  .shot { width: 100%; height: auto; border-radius: clamp(8px, 1.4vw, 18px); box-shadow: 0 30px 70px -20px rgb(20 8 50 / 0.6), 0 0 0 1px #3a3a3f; }
  .intro { display: grid; gap: 0 64px; margin-bottom: 48px; }
  .points { display: grid; gap: 28px 40px; }
  .points h3 { font-size: 17px; }
  .points p { margin-top: 4px; color: var(--vp-c-text-2); font-size: 15px; line-height: 1.55; }
  .points a:hover h3 { color: var(--vp-c-brand-1); }
  .points.three { margin-top: 48px; }
  .beside { display: grid; gap: 48px; align-items: center; }
  .beside .points { margin: 32px 0; }

  .cards { display: grid; gap: 16px; margin-top: 48px; }
  .tile { display: flex; flex-direction: column; justify-content: flex-end; min-height: 280px; padding: 28px; border-radius: 24px; background: var(--vp-c-bg-soft); transition: background-color 0.2s; }
  .tile:hover { background: var(--vp-c-brand-soft); }
  .tile p { max-width: 48ch; margin-top: 6px; color: var(--vp-c-text-2); font-size: 15px; line-height: 1.55; }
  .tile > :first-child { margin-bottom: auto; }
  .tile h3 { padding-top: 24px; }
  .usage { gap: 28px; min-height: 0; }
  .usage h3 { padding-top: 0; }
  .usage img { width: 100%; height: auto; border-radius: 14px; }
  .wave { display: flex; align-items: center; gap: 5px; height: 110px; }
  .wave i { flex: 1; max-width: 8px; border-radius: 9px; background: var(--vp-c-brand-3); }
  .tile:hover .wave i { animation: talk 0.9s ease-in-out calc(var(--n) * -0.11s) infinite alternate; }
  .hosts { display: grid; gap: 8px; }
  .hosts li { padding: 8px 14px; border-radius: 10px; background: var(--vp-c-bg); font-size: 14px; font-weight: 500; }
  .hosts em { float: right; color: var(--vp-c-text-2); font-style: normal; font-weight: 400; }
  .hosts li::before { content: ''; display: inline-block; width: 8px; height: 8px; margin-right: 10px; border-radius: 50%; background: #35b558; }

  .list { display: grid; margin-top: 40px; }
  .list a { display: grid; gap: 2px 24px; padding: 18px 4px; border-top: 1px solid var(--vp-c-divider); }
  .list a:hover strong { color: var(--vp-c-brand-1); }
  .list span { color: var(--vp-c-text-2); }

  .different { display: grid; gap: 0 48px; margin-top: 48px; }
  .different > div { padding: 28px 0; border-top: 1px solid var(--vp-c-divider); }
  .different dt { font-size: 24px; font-weight: 650; line-height: 1.25; letter-spacing: -0.02em; }
  .different dd { max-width: 46ch; margin: 10px 0 0; color: var(--vp-c-text-2); line-height: 1.6; }

  .faq { display: grid; gap: 32px; }
  .faq details { border-top: 1px solid var(--vp-c-divider); }
  .faq summary { padding: 20px 4px; font-size: 18px; font-weight: 600; cursor: pointer; }
  .faq summary:hover { color: var(--vp-c-brand-1); }
  .faq summary:focus-visible { outline: 2px solid var(--vp-c-brand-1); }
  .faq details p { max-width: 62ch; padding: 0 4px 24px; color: var(--vp-c-text-2); line-height: 1.65; }
  .faq details a { color: var(--vp-c-brand-1); font-weight: 600; }

  .install { text-align: center; }
  .install { padding-bottom: 112px; }
  .brew { display: inline-block; max-width: 100%; margin-top: 32px; padding: 14px 22px; border-radius: 12px; background: var(--vp-c-bg-soft); font-family: var(--vp-font-family-mono); font-size: 15px; overflow-x: auto; white-space: nowrap; }
  .buttons { display: flex; flex-wrap: wrap; justify-content: center; gap: 12px; margin-top: 24px; }
  .small { max-width: 60ch; margin: 28px auto 0; color: var(--vp-c-text-2); font-size: 14px; line-height: 1.6; }
  .small a { color: var(--vp-c-brand-1); text-decoration: underline; }

  @media (min-width: 720px) {
    .cards { grid-template-columns: 1fr 1fr; }
    .usage { grid-column: span 2; }
    .points.three { grid-template-columns: 1fr 1fr; }
    .fleet-cards { grid-template-columns: 1fr 1fr; }
    .different { grid-template-columns: 1fr 1fr; }
    .list a { grid-template-columns: 260px 1fr; }
  }
  @media (min-width: 1000px) {
    .inner { padding: 0 64px; }
    .intro { grid-template-columns: 1fr 1fr; align-items: end; }
    .points.three { grid-template-columns: repeat(3, 1fr); }
    .beside { grid-template-columns: 2fr 3fr; gap: 64px; }
    .fleet-top { grid-template-columns: 1fr 1fr; gap: 72px; }
    .fleet-cards { grid-template-columns: repeat(3, 1fr); }
    .faq { grid-template-columns: 1fr 2fr; }
  }
  /* a whole window is unreadable on a phone: show a part of it, larger */
  @media (max-width: 719px) {
    .shot, .fleet-shot { aspect-ratio: 1 / 1.1; object-fit: cover; object-position: right top; }
    .beside .shot { aspect-ratio: 1; object-position: left bottom; }
    .fleet-shot { object-position: 62% top; }
    .usage img { height: 150px; object-fit: cover; object-position: left; }
  }
  @media (max-width: 719px) { .brew { padding: 14px; font-size: 12px; } section { margin-top: 88px; } .fleet { padding: 72px 0; } }
  @media (prefers-reduced-motion: reduce) { .tile:hover .wave i { animation: none; } }
}
@keyframes talk { to { transform: scaleY(0.35); } }
</style>
