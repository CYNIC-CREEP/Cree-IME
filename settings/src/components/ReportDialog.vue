<script setup lang="ts">
import {ref,onActivated} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {Copy,FolderOpen,X} from 'lucide-vue-next'
import {notice} from '../services/native'

const props=defineProps<{habits?:boolean}>()
const dialog=ref<HTMLDialogElement|null>(null)
const acting=ref(false)
const path=ref(''),summary=ref(''),error=ref(''),copied=ref(false)
let pending=false
function show(file:string,description=''){
 path.value=file
 summary.value=description
 error.value=''
 copied.value=false
 pending=!dialog.value?.isConnected
 if(pending){notice.value=props.habits?'报告已生成，请在词库页查看':'诊断已完成，请在关于页查看报告';return}
 if(!dialog.value?.open)dialog.value?.showModal()
}
async function reportAction(copy:boolean){
 if(acting.value)return
 acting.value=true
 error.value=''
 try{await invoke(copy?'copy_report_file':'open_report_dir',{habits:!!props.habits});if(copy)copied.value=true}
 catch(e){error.value=String(e)}
 finally{acting.value=false}
}
onActivated(()=>{if(pending)show(path.value,summary.value)})
defineExpose({show})
</script>
<template>
<dialog ref="dialog" class="dict-dialog summary-dialog report" :aria-label="habits?'使用习惯报告':'诊断报告'">
 <div class="dialog-heading"><h2>{{habits?'使用习惯报告':'诊断报告已生成'}}</h2>
 <button aria-label="关闭" class="icon-button" @click="dialog?.close()"><X :size="18"/></button></div>
 <p v-if="summary" class="summary">{{summary}}</p>
 <p class="path">{{path}}</p>
 <slot/>
 <p v-if="error" role="alert">{{error}}</p>
 <footer class="dialog-actions">
   <button :disabled="acting" @click="reportAction(false)"><FolderOpen :size="16"/>打开所在文件夹</button>
   <button class="primary" :disabled="acting" @click="reportAction(true)"><Copy :size="16"/>{{copied?'已复制文件':'复制文件'}}</button>
 </footer>
</dialog>
</template>
<style scoped>
.summary{line-height:1.6;margin:18px 0 0}
.path{user-select:text;overflow-wrap:anywhere;color:var(--muted);margin:18px 0}
.report [role=alert]{overflow-wrap:anywhere}
</style>
