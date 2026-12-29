<script setup lang="ts">
import {useUpgradeDraft} from '../services/upgradeGuard'
import {computed,nextTick,onBeforeUnmount,onMounted,ref,watch} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {X} from 'lucide-vue-next'
import {act,busy,error,isNative,notice} from '../services/native'
import {openQuickWord,quickWordOpen,quickWordRevision} from '../services/quickWord'

const box=ref<HTMLDialogElement>(),field=ref<HTMLInputElement>()
const input=ref(''),word=computed(()=>input.value.trim()),choices=ref<string[][]>([])
const readings=ref<string[]>([]),problem=ref(''),reading=ref(false),saving=ref(false)
let recovered:undefined|{word:string,readings:string[]}
useUpgradeDraft('quick',()=>quickWordOpen.value && input.value.length>0,()=>{
  if(saving.value)throw Error()
  return {input:input.value,readings:readings.value}
},data=>{
  openQuickWord()
  if(!quickWordOpen.value)throw Error()
  recovered={word:data.input.trim(),readings:data.readings}
  input.value=data.input
})
const ready=computed(()=>isNative && !busy.value && !saving.value && !reading.value &&
  !problem.value && readings.value.length>0 && readings.value.length===Array.from(word.value).length)

function shortcut(e:KeyboardEvent){
  if(e.ctrlKey && e.shiftKey && e.code==='KeyN' && !e.isComposing && !e.metaKey && !e.altKey && !e.repeat){
    e.preventDefault()
    openQuickWord()
  }
}
onMounted(()=>window.addEventListener('keydown',shortcut))
onBeforeUnmount(()=>window.removeEventListener('keydown',shortcut))
watch(quickWordOpen,async open=>{
  if(open){box.value?.showModal();await nextTick();field.value?.focus()}
  else box.value?.close()
})
watch([word,quickWordOpen],([text,open],_,cleanup)=>{
  choices.value=[];readings.value=[];problem.value='';reading.value=false
  if(!open || !text)return
  if(!/^[\u3400-\u4dbf\u4e00-\u9fff\u{20000}-\u{2fa1f}]{1,32}$/u.test(text)){
    problem.value='请输入 1 到 32 个汉字，其他内容可用快捷短语'
    return
  }
  if(!isNative){problem.value='请在桌面应用中校对读音';return}
  let live=true
  reading.value=true
  const timer=setTimeout(async()=>{
    try{
      const options=await invoke<string[][]>('quick_word_options',{word:text})
      if(!live)return
      if(options.length!==Array.from(text).length || options.some(row=>!row.length))throw new Error('有字缺少读音，请检查用字')
      choices.value=options
      const prior=recovered?.word===text?recovered.readings:[]
      readings.value=options.map((row,i)=>row.includes(prior[i])?prior[i]:row[0])
      recovered=undefined
    }catch(e){if(live)problem.value=String(e)}
    finally{if(live)reading.value=false}
  },160)
  cleanup(()=>{live=false;clearTimeout(timer)})
})
function close(){
  if(saving.value)return
  recovered=undefined
  quickWordOpen.value=false
  input.value=''
}
async function save(){
  if(!ready.value)return
  saving.value=true;error.value='';notice.value=''
  try{
    const added=await invoke<boolean>('save_quick_word',{word:word.value,readings:[...readings.value]})
    if(!added){problem.value='个人词库已有这个词和读音';return}
    quickWordRevision.value++
    quickWordOpen.value=false;input.value=''
    if(await act('deploy'))notice.value='已加入个人词库'
    else error.value='词条已保存。应用失败，请稍后重试。'+error.value
  }catch(e){problem.value=String(e)}
  finally{saving.value=false}
}
</script>
<template>
<dialog ref="box" aria-labelledby="quick-word-title" class="quick-word" @cancel.prevent="close">
  <header><h2 id="quick-word-title">快速造词</h2><button class="icon-button" :disabled="saving" aria-label="取消造词" @click="close"><X :size="19"/></button></header>
  <input ref="field" v-model="input" placeholder="输入或粘贴一个词" aria-label="词语" :disabled="saving" @keydown.enter="!$event.isComposing && save()"/>
  <div v-if="choices.length" class="sounds">
    <div v-for="(row,i) in choices" :key="i" class="sound">
      <strong>{{ Array.from(word)[i] }}</strong>
      <span v-if="row.length===1">{{row[0]}}</span>
      <button v-else v-for="sound in row" :key="sound" :disabled="saving" :aria-pressed="readings[i]===sound" @click="readings[i]=sound">{{sound}}</button>
    </div>
  </div>
  <p v-if="reading" role="status">正在查读音…</p>
  <p v-if="problem" role="alert">{{problem}}</p>
  <footer><button class="primary" :disabled="!ready" @click="save">{{saving?'正在保存':'保存并应用'}}</button></footer>
</dialog>
</template>
<style scoped>
.quick-word{margin:auto;width:min(448px,92vw);max-height:86vh;overflow:auto;background:var(--paper);color:var(--ink);border:1px solid var(--line);padding:20px 24px 24px;border-radius:22px;box-shadow:0 14px 48px #14284722}
.quick-word::backdrop{background:#15254045}
header,footer,.sound{display:flex;align-items:center;gap:8px}
header{justify-content:space-between;margin-bottom:16px}header h2{font-size:19px;color:var(--ink);margin:0}
input{border:1px solid var(--line);border-radius:14px;width:100%;background:var(--bg);padding:12px 14px}
.sounds{margin-top:12px;max-height:38vh;overflow:auto}.sound{min-height:44px;flex-wrap:wrap;padding:6px 0}
.sound+.sound{border-top:1px solid var(--line)}.sound strong{width:30px;text-align:center}
.sound span,.sound button{padding:5px 10px;border-radius:10px}.sound button:hover{background:var(--hover)}
.sound button[aria-pressed=true]{background:var(--selected);color:var(--accent)}
p{margin-top:12px;font-size:13px;color:var(--muted)}p[role=alert]{color:var(--ink)}
footer{margin-top:20px;justify-content:flex-end}
</style>
