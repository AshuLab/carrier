<script setup lang="ts">
import { computed, onBeforeUnmount, ref } from 'vue'
import DemoChat from './DemoChat.vue'
import { demoSessions, type DemoState } from './demo'

const names: Record<DemoState, string> = { needs: 'Needs you', working: 'Working', done: 'Done' }

const sessions = ref(demoSessions())
const open = ref(sessions.value[0])
const waiting = computed(() => sessions.value.filter((session) => session.state === 'needs').length)
const rows = computed(() => (['needs', 'working', 'done'] as const).flatMap((state) => sessions.value.filter((session) => session.state === state)))

let timers: ReturnType<typeof setTimeout>[] = []
const later = (run: () => void, ms: number) => timers.push(setTimeout(run, ms))
const stop = () => {
  timers.forEach(clearTimeout)
  timers = []
}
onBeforeUnmount(stop)

function answer(yes: boolean) {
  const session = open.value
  session.allowed = yes
  session.state = 'working'
  later(() => (session.state = 'done'), yes ? 1600 : 600)
  later(() => {
    const next = sessions.value.find((other) => other.state === 'needs')
    if (open.value === session && next) open.value = next
  }, 4200)
}

function restart() {
  stop()
  sessions.value = demoSessions()
  open.value = sessions.value[0]
}
</script>

<template>
  <div class="demo">
    <div class="stage">
      <div class="window" role="group" aria-label="Demo of Carrier on a Mac">
        <div class="sidebar">
          <div class="lights" aria-hidden="true"><i /><i /><i /></div>
          <p class="head">Sessions</p>
          <TransitionGroup name="row" tag="ul">
            <li v-for="session in rows" :key="session.title">
              <button type="button" :class="{ open: session === open }" :aria-pressed="session === open" @click="open = session">
                <span class="title">{{ session.title }}</span>
                <span class="state" :class="session.state">{{ names[session.state] }}</span>
                <span class="where">{{ session.agent }}, {{ session.host }}</span>
              </button>
            </li>
          </TransitionGroup>
        </div>
        <div class="pane" aria-live="polite">
          <p class="head">{{ open.title }}</p>
          <DemoChat :session="open" @answer="answer" />
        </div>
      </div>
      <div class="phone" role="group" aria-label="The same session on an iPhone">
        <p class="head">{{ open.title }}</p>
        <p class="where">{{ open.host }}</p>
        <DemoChat :session="open" @answer="answer" />
      </div>
    </div>
    <p class="hint">
      <template v-if="waiting">Try it: {{ waiting }} {{ waiting === 1 ? 'agent needs' : 'agents need' }} an answer. <span class="both">Reply on either screen.</span></template>
      <template v-else>Nobody is waiting for you. <button type="button" @click="restart">Play it again</button></template>
    </p>
  </div>
</template>

<style scoped>
.demo { max-width: 1152px; margin: 0 auto; padding: 0 24px; }
.stage { color: #edebf2; text-align: left; }
.window {
  display: grid;
  overflow: hidden;
  border: 1px solid #45414f;
  border-radius: 18px;
  background: #1a1820;
  box-shadow: 0 30px 80px -20px rgb(20 8 50 / 0.55);
}
.sidebar { padding: 16px 12px; background: #24212c; }
.lights { display: flex; gap: 8px; padding: 0 8px 16px; }
.lights i { width: 11px; height: 11px; border-radius: 50%; background: #ff5f57; }
.lights i:nth-child(2) { background: #febc2e; }
.lights i:nth-child(3) { background: #28c840; }
.head { font-size: 15px; font-weight: 650; }
.sidebar .head { padding: 0 8px 8px; }
ul { position: relative; }
li button {
  display: grid;
  grid-template-columns: 1fr auto;
  gap: 2px 8px;
  width: 100%;
  padding: 9px 10px;
  border-radius: 10px;
  text-align: left;
}
li button:hover { background: #2e2a38; }
li button.open { background: #3b3450; }
li button:focus-visible { outline: 2px solid #b79cff; outline-offset: -2px; }
.title { overflow: hidden; font-size: 13px; font-weight: 550; text-overflow: ellipsis; white-space: nowrap; }
.state { font-size: 12px; font-weight: 600; }
.needs { color: #ffb04d; }
.working { color: #b79cff; }
.done { color: #6fd38a; }
.where { grid-column: 1 / -1; color: #a9a6b3; font-size: 12px; }
.pane { min-height: 380px; padding: 20px; }
.pane .head { padding-bottom: 20px; }
.phone, .both { display: none; }
.hint { min-height: 28px; margin-top: 24px; color: var(--vp-c-text-2); font-size: 15px; text-align: center; }
.hint button { color: var(--vp-c-brand-1); font-weight: 600; text-decoration: underline; text-underline-offset: 3px; }
.row-move { transition: transform 0.45s cubic-bezier(0.2, 0.8, 0.2, 1); }
@media (min-width: 720px) {
  .window { grid-template-columns: 260px 1fr; min-height: 480px; }
}
@media (min-width: 1000px) {
  .demo { padding: 0 64px; }
  .stage { position: relative; padding: 0 200px 48px 0; }
  .both { display: inline; }
  .window { min-height: 540px; }
  .pane { padding-right: 84px; }
  .phone {
    position: absolute;
    right: 0;
    bottom: 0;
    display: block;
    width: 262px;
    height: 540px;
    padding: 34px 16px 16px;
    border: 7px solid #08070a;
    border-radius: 44px;
    outline: 1px solid #55505f;
    background: #000;
    box-shadow: 0 30px 70px -10px rgb(0 0 0 / 0.6);
  }
  .phone .head,
  .phone > .where { text-align: center; }
  .phone > .where { padding-bottom: 24px; }
}
@media (prefers-reduced-motion: reduce) { .row-move { transition: none; } }
</style>
