<script setup lang="ts">
import {BookOpen,FolderOpen,RotateCw} from 'lucide-vue-next'
import {defineAsyncComponent,nextTick,onActivated,ref} from 'vue'
import {act,busy,isNative} from '../services/native'
import {displayVersion} from '../services/version'
import Diagnostics from '../components/Diagnostics.vue'
import ManualLink from '../components/ManualLink.vue'
import {autoStart,autoBusy,autoError,refreshAuto} from '../services/systemInput'
import CreeSwitch from '../components/CreeSwitch.vue'
import HelpTip from '../components/HelpTip.vue'
const Manual=defineAsyncComponent(()=>import('./Manual.vue'))
const reading=ref(false)
let position=0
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
  <span class="brand-icon hero-icon">Cree</span>
  <div><h2>Cree IME {{displayVersion}} Beta</h2><small>万象 Base 18.2.1 / librime 1.18.0</small></div>
 </div>
 <div class="panel">
  <ManualLink id="open-manual" label="使用手册" @click="openManual"><BookOpen :size="18" aria-hidden="true"/></ManualLink>
  <div class="setting">
   <span class="field-label">开机自启动<HelpTip text="登录 Windows 时静默启动输入服务。关闭后，首次使用时仍可启动。"/></span>
   <CreeSwitch :aria-busy="autoBusy" label="开机自启动" :model-value="autoStart??false" :disabled="!isNative||autoBusy" @update:model-value="refreshAuto($event)"/>
  </div>
  <div v-if="autoError" role="alert"><small>{{autoError}}</small> <button class="primary" :disabled="autoBusy" @click="refreshAuto()">重试</button></div>
  <div class="setting">
   <span class="field-label">重启输入法服务<HelpTip text="输入异常时可手动重启。请先确认或取消尚未上屏的内容。"/></span>
   <button class="icon-button" aria-label="重启服务" title="重启服务" :disabled="!isNative||busy" @click="act('maintenance',{action:'restart'},'已请求重启')"><RotateCw :size="18"/></button>
  </div>
 </div>
 </template>
 <KeepAlive include="Diagnostics">
  <Manual v-if="reading" @close="closeManual"/>
  <template v-else><Diagnostics/></template>
 </KeepAlive>
 <div v-if="!reading" class="panel">
  <div class="setting folders">
   <span class="field-label"><FolderOpen :size="18"/>打开目录</span>
   <div class="row-actions">
    <button class="primary" aria-label="打开用户目录" :disabled="!isNative||busy" @click="act('open_user_dir')">用户</button>
    <button class="primary" aria-label="打开程序目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'program'})">程序</button>
    <button class="primary" aria-label="打开日志目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'logs'})">日志</button>
   </div>
  </div>
 </div>
</section>
</template>
<style scoped>
.folders,.folders .row-actions{flex-wrap:wrap}
</style>
