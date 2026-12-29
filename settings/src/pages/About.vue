<script setup lang="ts">
import brandIcon from '../../../cree/resource/cree.ico?url'
import {BookOpen,Power} from 'lucide-vue-next'
import {defineAsyncComponent,nextTick,onActivated,ref} from 'vue'
import {isNative} from '../services/native'
import {displayVersion} from '../services/version'
import Diagnostics from '../components/Diagnostics.vue'
import ManualLink from '../components/ManualLink.vue'
import {autoStart,autoBusy,autoError,refreshAuto} from '../services/systemInput'
import CreeSwitch from '../components/CreeSwitch.vue'
import HelpTip from '../components/HelpTip.vue'
const Manual=defineAsyncComponent(()=>import('./Manual.vue'))
const reading=ref(false)
let position=0
function toggleStartup(event:MouseEvent){
 if(!(event.target instanceof Element)||event.target.closest('button,.help-tip'))return
 const el=event.currentTarget as HTMLElement
 el.querySelector<HTMLButtonElement>('button.cree-switch:not(:disabled)')?.click()
}
function openManual(){
  position=document.querySelector('main')?.scrollTop??0
  reading.value=true
}
async function closeManual(){
  reading.value=false
  await nextTick()
  document.querySelector('main')?.scrollTo({top:position})
  document.getElementById('open-manual')?.focus({preventScroll:true})
}
onActivated(()=>{reading.value=false;void refreshAuto()})
</script>
<template>
<section class="page">
 <template v-if="!reading">
 <h1>关于</h1>
 <div class="hero">
  <img class="brand-icon hero-icon" :src="brandIcon" alt="Cree" draggable="false"/>
  <div><h2>Cree IME {{displayVersion}} Beta</h2><small>万象 Base 18.2.1 / librime 1.18.0</small></div>
 </div>
 <div class="panel">
  <ManualLink id="open-manual" label="使用手册" @click="openManual"><BookOpen :size="18" aria-hidden="true"/></ManualLink>
  <div class="setting auto-start" @click="toggleStartup">
   <span class="field-label"><Power :size="18" aria-hidden="true"/>开机自启动<HelpTip text="登录 Windows 时静默启动输入服务。关闭后，首次使用时仍可启动。"/></span>
   <CreeSwitch :aria-busy="autoBusy" label="开机自启动" :model-value="autoStart??false" :disabled="!isNative||autoBusy" @update:model-value="refreshAuto($event)"/>
  </div>
  <div v-if="autoError" role="alert"><small>{{autoError}}</small> <button class="primary" :disabled="autoBusy" @click="refreshAuto()">重试</button></div>
 </div>
 </template>
 <KeepAlive include="Diagnostics">
  <Manual v-if="reading" @close="closeManual"/>
  <template v-else><Diagnostics/></template>
 </KeepAlive>
</section>
</template>
<style scoped>
.auto-start{margin-inline:calc(-1 * var(--panel-gutter));padding-inline:var(--panel-gutter)}
.auto-start:has(.cree-switch:enabled){cursor:pointer}
.auto-start .field-label{gap:12px}
.auto-start .field-label>svg{color:var(--accent)}
</style>
