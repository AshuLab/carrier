<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'

const steps = [
  { who: 'You', text: 'Add the label', label: 'solve:ready' },
  { who: 'Author', text: 'Opens the pull request, with its tests.' },
  { who: 'Reviewer', text: 'Asks for a change: the empty list loses the filter.' },
  { who: 'Author', text: 'Fixes it and adds a test for it.' },
  { who: 'Reviewer', text: 'Finds nothing left to fix.' },
  { who: 'You', text: 'Test it and merge. Carrier never does that for you.' },
]

// All of it shows with no script or with reduced motion.
const shown = ref(steps.length)
const thread = ref<HTMLElement>()
let watcher: IntersectionObserver | undefined
let timer: ReturnType<typeof setInterval> | undefined

onMounted(() => {
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return
  shown.value = 0
  watcher = new IntersectionObserver(([entry]) => {
    if (!entry.isIntersecting) return
    watcher?.disconnect()
    shown.value = 1
    timer = setInterval(() => {
      shown.value += 1
      if (shown.value >= steps.length) clearInterval(timer)
    }, 700)
  }, { threshold: 0.3 })
  watcher.observe(thread.value!)
})
onBeforeUnmount(() => {
  watcher?.disconnect()
  clearInterval(timer)
})
</script>

<template>
  <ol ref="thread">
    <li v-for="(step, index) in steps" :key="index" :class="[step.who.toLowerCase(), { hidden: index >= shown }]">
      <strong>{{ step.who }}</strong>
      <span>{{ step.text }} <code v-if="step.label">{{ step.label }}</code></span>
    </li>
  </ol>
</template>

<style scoped>
ol { position: relative; display: grid; gap: 12px; }
li {
  display: grid;
  grid-template-columns: 84px 1fr;
  gap: 12px;
  padding: 14px 18px;
  border-radius: 14px;
  background: rgb(255 255 255 / 0.09);
  font-size: 15px;
  line-height: 1.5;
  transition: opacity 0.5s, transform 0.5s cubic-bezier(0.2, 0.8, 0.2, 1);
}
li.hidden { opacity: 0; transform: translateY(14px); }
.you { background: #fff; color: #24104f; }
.reviewer strong { color: #ffc27a; }
.author strong { color: #cbb8ff; }
code { padding: 2px 8px; border-radius: 999px; background: #e6dcff; font-family: var(--vp-font-family-mono); font-size: 13px; }
@media (max-width: 480px) { li { grid-template-columns: 1fr; gap: 2px; } }
</style>
