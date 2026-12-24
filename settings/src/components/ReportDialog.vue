<script setup lang="ts">
import {ref,onActivated} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {Copy,FolderOpen,X} from 'lucide-vue-next'
import {notice} from '../services/native'

const props=defineProps<{habits?:boolean}>()
const dialog=ref<HTMLDialogElement|null>(null)
const path=ref(''),summary=ref(''),error=ref(''),copied=ref(false)
let pending=false
function show(file:string,description=''){
 path.value=file
 summary.value=description
 error.value=''
 copied.value=false
 pending=!dialog.value?.isConnected
 if(pending){notice.value=props.habits?'报告已生成，请在词库页查看':'诊断已完成，请在关于页查看报告';return}
 dialog.value?.showModal()
}
async function reportAction(copy:boolean){
 error.value=''
 try{await invoke(copy?'copy_report_file':'open_report_dir',{habits:!!props.habits});if(copy)copied.value=true}
 catch(e){error.value=String(e)}
}
onActivated(()=>{if(pending)show(path.value,summary.value)})
defineExpose({show})
</script>
<template>
<dialog ref="dialog" class="dict-dialog report" :aria-label="habits?'使用习惯报告':'诊断报告'">
 <div class="report-title"><h2>{{habits?'使用习惯报告':'诊断报告已生成'}}</h2>
 <button aria-label="关闭" class="icon-button" @click="dialog?.close()"><X :size="18"/></button></div>
 <p v-if="summary" class="summary">{{summary}}</p>
 <p class="path">{{path}}</p>
 <slot/>
 <p v-if="error" role="alert">{{error}}</p>
 <div class="actions">
   <button @click="reportAction(false)"><FolderOpen :size="16"/>打开所在文件夹</button>
   <button class="primary" @click="reportAction(true)"><Copy :size="16"/>{{copied?'已复制文件':'复制文件'}}</button>
 </div>
</dialog>
</template>
<style scoped>
.report{width:min(455px,calc(100vw - 42px))}
.report-title,.actions,.actions button{display:flex;align-items:center;gap:8px}
.report-title{justify-content:space-between}.report h2{font-size:18px;font-weight:600}
.summary{line-height:1.6;margin:18px 0 0}
.path{user-select:text;overflow-wrap:anywhere;color:var(--muted);margin:18px 0}
.actions{justify-content:flex-end;flex-wrap:wrap;margin-top:22px}.actions button{padding:9px 14px}
</style>
