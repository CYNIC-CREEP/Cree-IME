<script setup lang="ts">
import {ref,onUnmounted} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import ReportDialog from './ReportDialog.vue'
import {Activity,FolderOpen,X} from 'lucide-vue-next'
import {act,busy,isNative} from '../services/native'
import {components,checkComponents} from '../services/componentAudit'
import HelpTip from './HelpTip.vue'
const running=ref(false),ending=ref(false),seconds=ref(30),error=ref('')
const dialog=ref<InstanceType<typeof ReportDialog>|null>(null)
const progress=ref<HTMLDialogElement|null>(null)
let timer:ReturnType<typeof setInterval>|undefined
async function diagnose(){
 if(!isNative||(!running.value&&busy.value))return
 if(!progress.value?.open)progress.value?.showModal()
 if(running.value)return
 error.value=''
 running.value=true
 seconds.value=30
 const end=Date.now()+30000
 // The native sampler owns the deadline, even while WebView timers are throttled.
 timer=setInterval(()=>{
   seconds.value=Math.max(0,Math.ceil((end-Date.now())/1000))
   if(!seconds.value)ending.value=true
 },250)
 try{
   const path=await invoke<string>('run_diagnostics')
   void checkComponents()
   progress.value?.close()
   dialog.value?.show(path)
 }catch(e){
   progress.value?.close()
   error.value=String(e)
 }finally{
   clearInterval(timer)
   running.value=false
   ending.value=false
 }
}
async function finish(){
 if(!running.value||ending.value)return
 ending.value=true
 error.value=''
 try{await invoke('finish_diagnostics')}
 catch(e){
   if(running.value){
     ending.value=seconds.value===0
     error.value=String(e)
   }
 }
}
onUnmounted(()=>clearInterval(timer))
</script>
<template>
<div class="panel diagnostic-tools">
 <div class="setting">
  <span class="field-label"><Activity :size="18" aria-hidden="true"/>输入法诊断<HelpTip text="检查组件和配置，采集最多 30 秒候选窗位置与耗时，结束后自动导出诊断报告。不记录输入文字，不上传。"/></span>
  <button class="primary" aria-haspopup="dialog" :disabled="!isNative||(!running&&busy)" @click="diagnose">
   {{running?'查看进度':'开始诊断'}}
  </button>
 </div>
 <div v-if="error&&!running" role="alert">{{error}}</div>
 <div class="setting folders">
  <span class="field-label"><FolderOpen :size="18" aria-hidden="true"/>打开目录</span>
  <div class="row-actions">
   <button class="primary" aria-label="打开用户目录" :disabled="!isNative||busy" @click="act('open_user_dir')">用户</button>
   <button class="primary" aria-label="打开程序目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'program'})">程序</button>
   <button class="primary" aria-label="打开日志目录" :disabled="!isNative||busy" @click="act('maintenance',{action:'logs'})">日志</button>
  </div>
 </div>
</div>
<dialog ref="progress" class="dict-dialog summary-dialog diagnostic-progress" aria-labelledby="diagnosis-title">
 <header class="dialog-heading">
  <h2 id="diagnosis-title">输入法诊断</h2>
  <button class="icon-button" title="后台运行" aria-label="关闭进度窗口" @click="progress?.close()">
   <X :size="18"/>
  </button>
 </header>
 <div class="progress-caption">
  <span role="status">{{ending?'正在生成报告…':'请切换到遇到问题的应用，输入并删除文字'}}</span>
  <strong v-if="!ending" role="timer">{{seconds}} 秒</strong>
 </div>
 <progress :value="ending?undefined:30-seconds" max="30" aria-label="诊断进度"/>
 <p v-if="running&&error" role="alert">{{error}}</p>
 <footer class="dialog-actions">
  <button @click="progress?.close()">后台运行</button>
  <button class="primary" :disabled="ending" @click="finish">{{ending?'生成中…':'结束并导出'}}</button>
 </footer>
</dialog>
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
.progress-caption{display:flex;align-items:center;gap:12px;justify-content:space-between;margin:18px 0 12px}
.progress-caption strong{white-space:nowrap;color:var(--accent);font-variant-numeric:tabular-nums}
.diagnostic-progress [role=alert]{overflow-wrap:anywhere;margin-top:12px}
</style>
