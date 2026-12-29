<script setup lang="ts">
import {computed,ref,onUnmounted} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import ReportDialog from './ReportDialog.vue'
import {Activity,FolderOpen} from 'lucide-vue-next'
import {act,busy,isNative} from '../services/native'
import {components,checkComponents} from '../services/componentAudit'
import HelpTip from './HelpTip.vue'
const running=ref(false),ending=ref(false),seconds=ref(30),error=ref('')
const dialog=ref<InstanceType<typeof ReportDialog>|null>(null)
const button=computed(()=>ending.value?'生成中…':running.value?'结束并导出':'开始诊断')
let timer:ReturnType<typeof setInterval>|undefined
async function diagnose(){
 if(!isNative||ending.value)return
 error.value=''
 if(running.value){
  ending.value=true
  try{await invoke('finish_diagnostics')}catch(e){ending.value=false;error.value=String(e)}
  return
 }
 const end=Date.now()+30000
 running.value=true;seconds.value=30
 timer=setInterval(()=>{seconds.value=Math.max(0,Math.ceil((end-Date.now())/1000));if(!seconds.value)ending.value=true},250)
 try{
   const path=await invoke<string>('run_diagnostics')
   void checkComponents()
   dialog.value?.show(path)
 }catch(e){error.value=String(e)}
 finally{clearInterval(timer);running.value=false;ending.value=false}
}
onUnmounted(()=>clearInterval(timer))
</script>
<template>
<div class="panel diagnostic-tools">
 <div class="setting">
  <span class="field-label"><Activity :size="18" aria-hidden="true"/>输入法诊断<HelpTip text="检查组件和配置，采集最多 30 秒候选窗位置与耗时，结束后自动导出诊断报告。不记录输入文字，不上传。"/></span>
  <button class="primary" :disabled="!isNative||ending||(!running&&busy)" @click="diagnose">{{button}}</button>
 </div>
 <div v-if="running" class="progress" role="status">
   <span>{{ending?'正在生成报告':'请切换到遇到问题的应用，输入并删除文字'}}</span>
   <span v-if="!ending">{{seconds}} 秒</span>
 </div>
 <div v-if="error" role="alert">{{error}}</div>
 <div class="setting folders">
  <span class="field-label"><FolderOpen :size="18" aria-hidden="true"/>打开目录</span>
  <div class="row-actions">
   <button class="primary" aria-label="打开用户目录" :disabled="!isNative||busy" @click="act('open_user_dir')">用户</button>
   <button class="primary" aria-label="打开程序目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'program'})">程序</button>
   <button class="primary" aria-label="打开日志目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'logs'})">日志</button>
  </div>
 </div>
</div>
<ReportDialog ref="dialog">
 <details v-if="components?.stale_apps.length"><summary>部分应用仍在使用旧组件</summary>
   <p>{{components.compatible_only?'这些应用仍使用兼容的旧组件，可以继续输入。':'这些应用仍使用旧组件。'}}应用重开后会自动切换。</p>
   <div v-for="app in components.stale_apps" :key="app">{{app}}</div>
 </details>
</ReportDialog>
</template>
<style scoped>
.diagnostic-tools .field-label{gap:12px}
.diagnostic-tools .field-label>svg{color:var(--accent);flex:none}
.folders,.folders .row-actions{flex-wrap:wrap}
.progress{display:flex;align-items:center;gap:8px;justify-content:space-between;padding:0 0 16px}
.progress span:last-child{white-space:nowrap}
</style>
