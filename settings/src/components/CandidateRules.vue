<script setup lang="ts">
import {computed,nextTick,onMounted,onUnmounted,ref,shallowRef} from 'vue'
import {ArrowDownNarrowWide,ArrowUpNarrowWide,EyeOff,Pin,Plus,Search,X} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import {act,busy,error,isNative} from '../services/native'
import {useUpgradeDraft} from '../services/upgradeGuard'
import {plainCode,wordMatches} from '../services/vocabulary'
import HelpTip from './HelpTip.vue'
import ManualLink from './ManualLink.vue'

const groups=[
 {value:'hide',label:'已隐藏',verb:'隐藏',icon:EyeOff},
 {value:'top',label:'已置顶',verb:'置顶',icon:Pin},
 {value:'down',label:'已降权',verb:'降权',icon:ArrowDownNarrowWide},
 {value:'up',label:'已提高优先级',verb:'提权',icon:ArrowUpNarrowWide}
] as const
type Group=typeof groups[number]
type Rule={code:string,text:string,action:Group['value']}
const rows=shallowRef<Rule[]>([]),group=shallowRef<Group>()
const dialog=ref<HTMLDialogElement>(),field=ref<HTMLInputElement>(),addButton=ref<HTMLButtonElement>()
const list=ref<HTMLDivElement>()
const filter=ref(''),editing=ref(false),code=ref(''),text=ref('')
const action=ref<Rule['action']>('hide')
const loaded=ref(false),loadError=ref(''),problem=ref('')
const candidates=shallowRef<string[]>([]),querying=ref(false),queriedCode=ref('')
const normalized=computed(()=>code.value.trim().toLowerCase())
const visible=computed(()=>{
 const q=filter.value.trim().toLowerCase(),spelling=plainCode(q)
 return rows.value.filter(r=>r.action===group.value?.value &&
    wordMatches({word:r.text.toLowerCase(),code:r.code},q,spelling))
})
const sections=computed(()=>groups.filter(g=>g.value!=='up'||rows.value.some(r=>r.action==='up')))
let epoch=0,queryEpoch=0
let opener:HTMLElement|null=null
useUpgradeDraft('candidates',()=>editing.value,
 ()=>({code:code.value,text:text.value,action:action.value}),
 async data=>{
   if(!addButton.value)throw Error()
   opener=addButton.value;editing.value=true
   action.value=data.action;code.value=data.code;text.value=data.text
   await nextTick()
   if(!dialog.value?.isConnected)throw Error()
   dialog.value.showModal();field.value?.focus({preventScroll:true})
 })

async function load(){
 if(!isNative)return
 const ticket=++epoch
 try{
   const result=await invoke<Rule[]>('read_candidate_rules')
   if(ticket!==epoch)return
   rows.value=result;loaded.value=true;loadError.value=''
 }catch(e){
   if(ticket===epoch){loaded.value=false;loadError.value=String(e)}
 }
}
onMounted(()=>{void load();window.addEventListener('focus',load)})
onUnmounted(()=>{epoch++;queryEpoch++;window.removeEventListener('focus',load)})

async function open(event:MouseEvent,category?:Group){
 if(busy.value||dialog.value?.open)return
 opener=event.currentTarget as HTMLElement
 filter.value='';problem.value=''
 group.value=category
 editing.value=!category
 action.value=category?.value??'hide'
 code.value='';clearQuery()
 await nextTick()
 if(!dialog.value?.isConnected)return
 dialog.value.showModal()
 field.value?.focus({preventScroll:true})
}
function close(){
 if(busy.value)return
 dialog.value?.close()
 editing.value=false
 group.value=undefined
 clearQuery()
 const button=opener?.isConnected?opener:addButton.value
 button?.focus({preventScroll:true})
 opener=null
}
function clearQuery(){
 queryEpoch++
 querying.value=false;queriedCode.value='';text.value='';candidates.value=[];problem.value=''
}
function search(){
 if(list.value)list.value.scrollTop=0
}
function clearSearch(){
 filter.value='';search();field.value?.focus()
}
async function query(){
 const k=normalized.value
 if(!/^[a-z]{1,64}$/.test(k)){problem.value='请输入完整拼音';return}
 if(!isNative||busy.value||querying.value)return
 const ticket=++queryEpoch
 querying.value=true;queriedCode.value='';problem.value=''
 try{
   const words=await invoke<string[]>('query_candidates',{code:k})
   if(ticket===queryEpoch){candidates.value=words;queriedCode.value=k}
 }catch(e){if(ticket===queryEpoch)problem.value=String(e)}
 finally{if(ticket===queryEpoch)querying.value=false}
}
async function save(row:Rule | (Omit<Rule,'action'>&{action:'reset'})){
 if(!loaded.value||busy.value)return
 if(!/^[a-z]{1,64}$/.test(row.code)||!row.text){problem.value='请填写拼音和候选词';return}
 const reset=row.action==='reset'
 problem.value=''
 if(!await act('edit_candidate_rule',{row},reset?'已恢复':'已生效')){
   problem.value=error.value||'保存失败，请重试'
   return
 }
 if(!reset)close()
 await load()
 if(reset && dialog.value?.open)field.value?.focus({preventScroll:true})
}
</script>

<template>
<div class="rule-heading">
 <h2 class="section-label">候选管理</h2>
 <HelpTip text="右键点击候选词，可置顶、降权或仅在这个拼音下隐藏。恢复不会删除学习记录。"/>
 <button ref="addButton" type="button" class="icon-button" aria-label="添加候选规则" title="添加候选规则"
   aria-haspopup="dialog" :disabled="busy||(isNative&&!loaded)" @click="open($event)"><Plus :size="17"/></button>
</div>
<div class="panel candidate-panel">
 <ManualLink v-for="item in sections" :key="item.value" :label="item.label" aria-haspopup="dialog"
   :disabled="busy" @click="open($event,item)">
  <component :is="item.icon" :size="18" aria-hidden="true"/>
 </ManualLink>
</div>
<div v-if="loadError&&!group&&!editing" role="alert" class="danger">{{loadError}} <button @click="load">重试</button></div>

<dialog ref="dialog" class="dict-dialog candidate-dialog" aria-labelledby="candidate-heading"
  @cancel.prevent="close" @click.self="!editing&&close()">
 <div v-if="group" class="rule-content">
  <header>
   <h2 id="candidate-heading"><component :is="group.icon" :size="19" aria-hidden="true"/>{{group.label}}</h2>
   <button type="button" class="icon-button close" :disabled="busy" aria-label="关闭" title="关闭" @click="close"><X :size="18"/></button>
  </header>
  <div class="search" role="search">
   <Search :size="17" aria-hidden="true"/>
   <input ref="field" v-model="filter" aria-label="搜索候选词或拼音" placeholder="搜索候选词或拼音"
     maxlength="256" autocomplete="off" spellcheck="false" @input="search"/>
   <button v-if="filter" type="button" aria-label="清空搜索" title="清空搜索" @click="clearSearch"><X :size="16"/></button>
  </div>
  <div ref="list" class="rule-list">
   <div v-if="!visible.length" class="empty" role="status">
    {{loadError?'无法读取记录':filter.trim()?'未找到匹配项':'暂无记录'}}
   </div>
   <div v-for="r in visible" :key="r.code+' '+r.text" class="setting item">
    <span class="word">{{r.text}}<small>{{r.code}}</small></span>
    <button type="button" class="primary" :disabled="busy||!loaded" :aria-label="'恢复 '+r.text"
       @click="save({...r,action:'reset'})">恢复</button>
   </div>
  </div>
 </div>
 <form v-else-if="editing" class="rule-content" @submit.prevent="save({code:normalized,text:text.trim(),action})">
  <header><h2 id="candidate-heading">添加候选规则</h2></header>
  <div class="search">
   <Search :size="17" aria-hidden="true"/>
   <input ref="field" v-model="code" aria-label="完整拼音" placeholder="完整拼音，例如 tijiao"
     maxlength="64" autocomplete="off" spellcheck="false" :disabled="busy"
     @input="clearQuery" @keydown.enter="!$event.isComposing&&($event.preventDefault(),query())"/>
   <button type="button" class="query" :disabled="!loaded||busy||querying||!normalized" @click="query">
     {{querying?'查询中…':'查询候选'}}
   </button>
  </div>
  <div v-if="queriedCode" class="choices">
   <span v-if="!candidates.length">未找到候选词</span>
   <button v-for="(w,i) in candidates" :key="i" type="button" :aria-pressed="text===w.trim()" :disabled="busy"
     @click="text=w.trim()">{{w}}</button>
  </div>
  <input v-model="text" class="word-input" aria-label="候选词" placeholder="候选词，例如 提交" maxlength="128" :disabled="busy"/>
  <div class="actions" role="group" aria-label="候选操作">
    <button v-for="item in groups" :key="item.value" type="button" :aria-pressed="action===item.value"
      :disabled="busy" @click="action=item.value">{{item.verb}}</button>
  </div>
  <footer class="dialog-actions">
    <button type="button" class="icon-button cancel" aria-label="取消添加" title="取消" :disabled="busy" @click="close"><X :size="18"/></button>
    <button type="submit" class="primary" :disabled="busy||!loaded||!normalized||!text.trim()">保存</button>
  </footer>
 </form>
 <div v-if="loadError||problem" role="alert" class="danger">{{loadError||problem}} <button v-if="loadError" @click="load">重试</button></div>
</dialog>
</template>

<style scoped>
.rule-heading,.candidate-dialog header,.candidate-dialog h2,.candidate-dialog footer{display:flex;align-items:center;gap:10px}
.rule-heading h2.section-label{margin:0}
.rule-heading button{margin-left:auto;width:32px;height:32px}
.candidate-dialog{width:min(504px,calc(100vw - 40px));padding:0}
.rule-content{display:grid;grid-template-columns:minmax(0,1fr);gap:16px;padding:22px;min-width:0}
.candidate-dialog header{justify-content:space-between;min-height:36px}
.candidate-dialog h2{margin:0;font-size:19px;font-weight:600;color:var(--ink)}
.candidate-dialog h2 svg{color:var(--accent)}
.candidate-dialog .search{margin:0;gap:10px;min-height:46px;background:var(--bg)}
.search input,.search input:focus,.search input:focus-visible{border:0;outline:0;box-shadow:none}
.search button{display:grid;place-items:center;min-height:20px;flex:none}
.search button:not(:disabled):hover{background:none;color:var(--accent)}
.search button.query{font-size:13px;color:var(--accent);padding-inline:4px}
.rule-list{height:clamp(110px,39vh,312px);overflow:auto;overscroll-behavior:contain;scrollbar-width:thin;scrollbar-color:var(--line) transparent}
.rule-list .empty{display:grid;place-items:center;height:100%;padding:0}
.rule-list .word{display:grid;min-width:0;gap:3px;overflow-wrap:anywhere;user-select:text}
.item,.item button{flex-wrap:nowrap}
.item button{flex:none;align-self:center}
.word-input{flex:none;width:100%;min-height:46px;padding:12px 15px;border:1px solid var(--line);background:var(--bg);border-radius:var(--radius-pill)}
.word-input:focus{outline:0;border-color:var(--accent);box-shadow:0 0 0 2px color-mix(in srgb,var(--accent) 15%,transparent)}
.choices{display:flex;flex-wrap:wrap;gap:6px;max-height:156px;overflow:auto}
.choices button{padding:6px 10px;background:var(--bg);border-radius:12px;overflow-wrap:anywhere}
.actions{display:grid;grid-template-columns:repeat(4,1fr);gap:6px;padding:4px;border-radius:var(--radius-pill);background:var(--bg)}
.actions button{padding:8px 0;border-radius:var(--radius-pill)}
.candidate-dialog button[aria-pressed=true]{background:var(--selected);color:var(--accent)}
.candidate-dialog button:hover,.candidate-dialog button:active{transform:none}
.candidate-dialog footer{justify-content:flex-end;margin-top:6px}
.candidate-dialog .cancel,.candidate-dialog .close{border-radius:var(--radius-pill);background:var(--bg)}
.candidate-dialog .cancel{width:42px;height:42px}
.candidate-dialog .cancel:hover,.candidate-dialog .close:hover{background:var(--hover);color:var(--ink)}
.candidate-dialog footer .primary{min-height:42px}
.candidate-dialog [role=alert]{margin:0 22px 22px;overflow-wrap:anywhere}
</style>
