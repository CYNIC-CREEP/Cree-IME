<script setup lang="ts">
import {computed,ref,onUnmounted} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import ReportDialog from './ReportDialog.vue'
import {busy,isNative} from '../services/native'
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
<div class="panel">
 <div class="setting">
  <span class="field-label">输入法诊断<HelpTip text="检查组件和配置，采集最多 30 秒候选窗位置与耗时，结束后自动导出诊断报告。不记录输入文字，不上传。"/></span>
  <button class="primary" :disabled="!isNative||ending||(!running&&busy)" @click="diagnose">{{button}}</button>
 </div>
 <div v-if="running" class="progress" role="status">
   <span>{{ending?'正在生成报告':'请切换到遇到问题的应用，输入并删除文字'}}</span>
   <span v-if="!ending">{{seconds}} 秒</span>
 </div>
 <div v-if="error" role="alert">{{error}}</div>
</div>
<ReportDialog ref="dialog">
 <details v-if="components?.stale_apps.length"><summary>部分应用仍在使用旧组件</summary>
   <p>保存工作后重新打开这些应用</p>
   <div v-for="app in components.stale_apps" :key="app">{{app}}</div>
 </details>
</ReportDialog>
</template>
<style scoped>
.progress{display:flex;align-items:center;gap:8px;justify-content:space-between;padding:0 0 16px}
.progress span:last-child{white-space:nowrap}
</style>
