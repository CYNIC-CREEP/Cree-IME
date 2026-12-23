<script setup lang="ts">
import {computed,ref,onMounted,onUnmounted} from 'vue'
import {ChevronRight,Plus,X} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import {act,busy,isNative} from '../services/native'
import HelpTip from './HelpTip.vue'
import CreeSelect from './CreeSelect.vue'
type Rule={code:string,text:string,action:string}
const groups=[
 {value:'hide',label:'已隐藏',verb:'不再显示'},
 {value:'top',label:'已置顶',verb:'置顶'},
 {value:'down',label:'已降权',verb:'降低优先级'},
 {value:'up',label:'已提高优先级',verb:'提高优先级'}
]
const options=groups.map(g=>({value:g.value,label:g.verb}))
const rows=ref<Rule[]>([]),tab=ref(''),filter=ref(''),editing=ref(false)
const code=ref(''),text=ref(''),action=ref('hide'),loaded=ref(false)
const message=ref(''),candidates=ref<string[]>([]),querying=ref(false),queriedCode=ref('')
const normalized=computed(()=>code.value.trim().toLowerCase())
const visible=computed(()=>rows.value.filter(r=>r.action===tab.value &&
 (r.code+' '+r.text).includes(filter.value.trim().toLowerCase())))
const sections=computed(()=>groups.filter(g=>g.value!=='up'||rows.value.some(r=>r.action==='up')))
let epoch=0
async function load(){
 if(!isNative)return
 const ticket=++epoch
 try{
   const list=await invoke<Rule[]>('read_candidate_rules')
   if(ticket!==epoch)return
   rows.value=list;loaded.value=true;message.value=''
 }catch(e){if(ticket===epoch){loaded.value=false;message.value=String(e)}}
}
onMounted(()=>{void load();window.addEventListener('focus',load)})
onUnmounted(()=>{epoch++;window.removeEventListener('focus',load)})
function toggle(value:string){
 tab.value=tab.value===value?'':value
 filter.value='';editing.value=false
}
async function query(){
 const k=normalized.value
 if(!/^[a-z]{1,64}$/.test(k)){message.value='请输入完整拼音';return}
 if(busy.value||querying.value)return
 querying.value=true;queriedCode.value='';message.value=''
 try{
   const words=await invoke<string[]>('query_candidates',{code:k})
   if(normalized.value===k){candidates.value=words;queriedCode.value=k}
 }catch(e){message.value=String(e)}finally{querying.value=false}
}
async function save(row:Rule){
 if(!loaded.value||busy.value)return
 if(!/^[a-z]{1,64}$/.test(row.code)||!row.text){message.value='请填写拼音并选择候选词';return}
 if(await act('edit_candidate_rule',{row},row.action==='reset'?'已恢复':'已生效')){
   editing.value=false;code.value='';text.value='';queriedCode.value=''
   await load()
 }
}
</script>
<template>
<div class="rule-heading">
 <h2 class="section-label">候选管理</h2>
 <HelpTip text="右键点击候选词，可置顶、降低优先级或仅在这个拼音下隐藏。恢复不会删除学习记录。"/>
 <button type="button" class="icon-button" :aria-label="editing?'关闭添加':'添加候选规则'" :disabled="!loaded||busy" @click="editing=!editing;tab=''"><X v-if="editing" :size="17"/><Plus v-else :size="17"/></button>
</div>
<div class="panel candidate-panel">
 <div v-if="editing" class="editor">
   <div class="row-actions">
    <input v-model="code" aria-label="完整拼音" placeholder="拼音，例如 tijiao" maxlength="64" @input="text='';queriedCode=''" @keydown.enter.prevent="query"/>
    <button class="primary" :disabled="!loaded||busy||querying||!normalized" @click="query">{{querying?'查询中…':'查询候选'}}</button>
   </div>
   <div v-if="queriedCode===normalized&&queriedCode" class="choices">
     <span v-if="!candidates.length">未找到候选词</span>
     <button v-for="(w,i) in candidates" :key="i" :class="{primary:text===w.trim()}" @click="text=w.trim()">{{w}}</button>
   </div>
   <input v-model="text" aria-label="候选词" placeholder="候选词，例如 提交" maxlength="128"/>
   <div class="row-actions">
    <CreeSelect label="候选操作" :model-value="action" :options="options" :disabled="busy" @update:model-value="action=String($event)"/>
    <button class="primary" :disabled="busy||!loaded||!normalized||!text.trim()" @click="save({code:normalized,text:text.trim(),action})">保存</button>
   </div>
 </div>
 <template v-for="g in sections" :key="g.value">
   <button class="setting section-toggle" type="button" :aria-expanded="tab===g.value" @click="toggle(g.value)">
    {{g.label}}<ChevronRight :size="16" :class="{open:tab===g.value}"/>
   </button>
   <div v-if="tab===g.value" class="expanded">
     <input v-if="rows.some(r=>r.action===tab)" v-model="filter" aria-label="搜索候选词或拼音" placeholder="搜索候选词或拼音"/>
     <div v-if="!visible.length" class="empty">{{filter?'未找到匹配项':'暂无记录'}}</div>
     <div v-for="r in visible" :key="r.code+' '+r.text" class="setting item">
      <span>{{r.text}}</span><span class="reading">{{r.code}}</span>
      <button class="primary" :disabled="busy||!loaded" @click="save({...r,action:'reset'})">恢复</button>
     </div>
   </div>
 </template>
 <div v-if="message" role="alert">{{message}} <button v-if="!loaded" @click="load">重试</button></div>
</div>
</template>
<style scoped>
.rule-heading,.section-toggle,.item{display:flex;align-items:center;gap:10px}
.rule-heading{margin:18px 0 6px 8px}.rule-heading h2.section-label{margin:0}.rule-heading button{margin-left:auto}
.section-toggle{width:100%;justify-content:space-between;border-radius:0;text-align:left}
.section-toggle:hover:not(:disabled){transform:none}.section-toggle svg,.reading,.empty{color:var(--muted)}
.open{transform:rotate(90deg)}.editor,.expanded{display:grid;gap:10px;padding:12px 0}
.expanded{max-height:340px;overflow:auto}.item span{overflow-wrap:anywhere}.item button{margin-left:auto;flex-shrink:0}
.choices{display:flex;flex-wrap:wrap;gap:6px;max-height:150px;overflow:auto}.choices button{padding:5px 10px;white-space:normal;overflow-wrap:anywhere}
.editor input,.expanded input{min-width:0;width:100%}.row-actions button{flex-shrink:0}
</style>
