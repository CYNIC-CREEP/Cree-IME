<script setup lang="ts">
import {ref} from 'vue'
import Phrases from './Phrases.vue'
import Guide from './Guide.vue'
const tab=ref<'manage'|'reference'>('manage')
</script>
<template>
<section class="page phrase-center">
  <div class="page-heading"><h1>短语</h1></div>
  <div class="segment phrase-tabs" role="group" aria-label="短语视图">
    <button :class="{selected:tab==='manage'}" :aria-pressed="tab==='manage'" @click="tab='manage'">短语管理</button>
    <button :class="{selected:tab==='reference'}" :aria-pressed="tab==='reference'" @click="tab='reference'">输入指南</button>
  </div>
  <KeepAlive><component :is="tab==='manage'?Phrases:Guide" :embedded="true"/></KeepAlive>
</section>
</template>
