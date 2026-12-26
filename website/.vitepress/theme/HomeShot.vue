<script setup lang="ts">
import { withBase } from 'vitepress'
</script>

<template>
  <div class="row">
    <img class="ipad" :src="withBase('/home-ipad.png')" alt="Carrier on an iPad: the sessions beside a conversation" width="1200" height="1600" loading="lazy" />
    <img class="duo" :src="withBase('/home-duo.png')" alt="Carrier on an open iPhone Duo: the list of sessions" width="800" height="1137" loading="lazy" />
    <img class="iphone" :src="withBase('/home-approve.png')" alt="Carrier on an iPhone asking to allow a command" width="600" height="1304" loading="lazy" />
  </div>
</template>

<style scoped>
.row { display: flex; align-items: flex-end; justify-content: center; gap: 3%; }
/* the frame of each device, drawn here: no vendor art */
img { height: auto; border: solid #101012; outline: 1px solid #3a3a3f; background: #000; box-shadow: 0 24px 50px -12px rgb(0 0 0 / 0.45); }
.ipad { width: 43%; border-width: clamp(3px, 0.7vw, 8px); border-radius: clamp(8px, 2vw, 22px); }
.duo { width: 31%; border-width: clamp(3px, 0.6vw, 7px); border-radius: clamp(8px, 2vw, 24px); }
.iphone { width: 19%; border-width: clamp(2px, 0.5vw, 6px); border-radius: clamp(9px, 2.6vw, 30px); }
</style>
