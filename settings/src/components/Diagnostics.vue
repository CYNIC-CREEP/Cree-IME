<script setup lang="ts">
import {computed,ref,onActivated,onUnmounted,nextTick} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {Copy,FolderOpen,X} from 'lucide-vue-next'
import {busy,isNative,notice} from '../services/native'
import {components,checkComponents} from '../services/componentAudit'
import HelpTip from './HelpTip.vue'
const running=ref(false),ending=ref(false),seconds=ref(30),path=ref(''),error=ref(''),copied=ref(false)
const dialog=ref<HTMLDialogElement|null>(null)
let pendingReport=false
function showReport(){
 if(!dialog.value?.isConnected){pendingReport=true;notice.value='诊断已完成，请在关于页查看报告';return}
 pendingReport=false
 dialog.value.showModal()
}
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
 running.value=true;copied.value=false;seconds.value=30
 timer=setInterval(()=>{seconds.value=Math.max(0,Math.ceil((end-Date.now())/1000));if(!seconds.value)ending.value=true},250)
 try{
   path.value=await invoke<string>('run_diagnostics')
   void checkComponents()
   await nextTick()
   showReport()
 }catch(e){error.value=String(e)}
 finally{clearInterval(timer);running.value=false;ending.value=false}
}
async function reportAction(copy:boolean){
 error.value=''
 try{await invoke(copy?'copy_report_file':'open_report_dir');if(copy)copied.value=true}
 catch(e){error.value=String(e)}
}
onActivated(()=>{if(pendingReport)showReport()})
onUnmounted(()=>clearInterval(timer))
</script>
<template>
<div class="panel">
 <div class="setting">
  <span class="field-label">输入法诊断<HelpTip text="检查组件和配置，采集最多 30 秒候选窗位置与耗时，结束后自动导出诊断报告。不记录输入文字，不上传。"/></span>
  <button class="primary" :disabled="!isNative||ending||(!running&&busy)" @click="diagnose">{{button}}</button>
 </div>
 <div v-if="running" class="progress" role="status">
   <span>{{ending?'正在生成报告':'请切换到遇到问题的应用，输入并删除文字'}}</span>
   <span v-if="!ending">{{seconds}} 秒</span>
 </div>
 <div v-if="error&&!dialog?.open" role="alert">{{error}}</div>
</div>
<dialog ref="dialog" class="dict-dialog report" aria-labelledby="report-title" @close="error=''">
 <div class="report-title"><h2 id="report-title">诊断报告已生成</h2>
 <button aria-label="关闭" class="icon-button" @click="dialog?.close()"><X :size="18"/></button></div>
 <p class="path">{{path}}</p>
 <details v-if="components?.stale_apps.length"><summary>部分应用仍在使用旧组件</summary>
   <p>保存工作后重新打开这些应用</p>
   <div v-for="app in components.stale_apps" :key="app">{{app}}</div>
 </details>
 <p v-if="error" role="alert">{{error}}</p>
 <div class="actions">
   <button @click="reportAction(false)"><FolderOpen :size="16"/>打开所在文件夹</button>
   <button class="primary" @click="reportAction(true)"><Copy :size="16"/>{{copied?'已复制文件':'复制文件'}}</button>
 </div>
</dialog>
</template>
<style scoped>
.report{width:min(455px,calc(100vw - 42px))}
.report-title,.progress,.actions,.actions button{display:flex;align-items:center;gap:8px}
.report-title,.progress{justify-content:space-between}.report h2{font-size:18px;font-weight:600}
.progress{padding:0 0 16px}.progress span:last-child{white-space:nowrap}
.path{user-select:text;overflow-wrap:anywhere;color:var(--muted);margin:18px 0}
.actions{justify-content:flex-end;flex-wrap:wrap;margin-top:22px}.actions button{padding:9px 14px}
</style>
