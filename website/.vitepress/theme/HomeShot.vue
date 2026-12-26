<script setup lang="ts">
import { withBase } from 'vitepress'

</script>

<template>
  <div class="home-shot">
    <img
      class="mac"
      :src="withBase('/app-chat.png')"
      alt="Carrier on a Mac: the sessions of several hosts in the sidebar and a conversation with tool calls, subagents and approvals"
      width="2100"
      height="1225"
    />
    <div class="row">
      <img class="device ipad" :src="withBase('/home-ipad.png')" alt="Carrier on an iPad: the sessions beside a conversation" width="1200" height="1600" />
      <img class="device duo" :src="withBase('/home-duo.png')" alt="Carrier on an open iPhone Duo: the list of sessions" width="800" height="1137" />
      <img class="device iphone" :src="withBase('/home-iphone.png')" alt="Carrier on an iPhone: sessions pinned, waiting for you and done" width="600" height="1304" />
    </div>
  </div>
</template>

<style scoped>
.home-shot {
  max-width: 1152px;
  margin: 0 auto;
  padding: 0 24px;
}
@media (min-width: 640px) {
  .home-shot { padding: 0 48px; }
}
@media (min-width: 960px) {
  .home-shot { padding: 0 64px; }
}
img {
  display: block;
  height: auto;
}
.mac {
  width: 100%;
}
.row {
  position: relative;
  display: flex;
  align-items: flex-end;
  justify-content: center;
  gap: 2.5%;
  margin-top: -14%;
}
/* the frame of each device, drawn here: no vendor art */
.device {
  border: solid #101012;
  outline: 1px solid #3a3a3f;
  background: #000;
  box-shadow: 0 18px 40px rgb(0 0 0 / 0.35);
}
.ipad {
  width: 33%;
  border-width: 7px;
  border-radius: 18px;
}
.duo {
  width: 25%;
  border-width: 6px;
  border-radius: 20px;
}
.iphone {
  width: 16%;
  border-width: 5px;
  border-radius: 24px;
}
@media (max-width: 639px) {
  .row { flex-wrap: wrap; gap: 12px 4%; margin-top: 12px; }
  .ipad { width: 80%; }
  .duo { width: 56%; }
  .iphone { width: 36%; }
}
</style>
