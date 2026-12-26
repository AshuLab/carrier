<script setup lang="ts">
import type { DemoSession } from './demo'

defineProps<{ session: DemoSession }>()
defineEmits<{ answer: [yes: boolean] }>()
</script>

<template>
  <div class="chat">
    <p class="mine">{{ session.asked }}</p>
    <p>{{ session.said }}</p>
    <div v-if="session.state === 'needs'" class="ask">
      <strong>Allow this command?</strong>
      <code>{{ session.command }}</code>
      <div class="answers">
        <button type="button" class="yes" @click="$emit('answer', true)">Yes</button>
        <button type="button" @click="$emit('answer', false)">No</button>
      </div>
    </div>
    <p v-else-if="session.state === 'working'" class="busy">Working<i /><i /><i /></p>
    <template v-else>
      <p v-if="session.allowed" class="ran"><code>{{ session.command }}</code></p>
      <p>{{ session.allowed === false ? 'Understood, I will not run it. Tell me what to do instead.' : session.result }}</p>
    </template>
  </div>
</template>

<style scoped>
.chat { display: flex; flex-direction: column; gap: 14px; font-size: 14px; line-height: 1.5; }
.mine { align-self: flex-end; max-width: 85%; padding: 8px 14px; border-radius: 16px 16px 4px 16px; background: #34303f; }
.ask { display: grid; gap: 10px; padding: 14px; border: 1px solid #7a5426; border-radius: 16px; background: #2a2119; }
code { font-family: var(--vp-font-family-mono); font-size: 12px; overflow-wrap: anywhere; }
.ask code { padding: 8px 10px; border-radius: 8px; background: #17130f; }
.answers { display: flex; gap: 8px; }
button { flex: 1; min-height: 40px; border-radius: 999px; background: #453a30; color: #fff; font-weight: 600; transition: transform 0.15s; }
button:active { transform: scale(0.97); }
button:focus-visible { outline: 2px solid #fff; outline-offset: 2px; }
.yes { background: #7c4fe0; }
.yes:hover { background: #6d3fd1; }
.ran { color: #a9a6b3; }
.ran::before { content: 'Ran '; }
.busy { color: #a9a6b3; }
.busy i { display: inline-block; width: 4px; height: 4px; margin-left: 4px; border-radius: 50%; background: currentColor; animation: blink 1s infinite; }
.busy i:nth-child(2) { animation-delay: 0.15s; }
.busy i:nth-child(3) { animation-delay: 0.3s; }
@keyframes blink { 50% { opacity: 0.2; } }
@media (prefers-reduced-motion: reduce) { .busy i { animation: none; } }
</style>
