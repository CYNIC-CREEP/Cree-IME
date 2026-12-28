<script setup lang="ts">
import {computed, onMounted, ref, watch} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {Plus, Download, Upload, Trash2, Search, CheckSquare, Pencil, RefreshCw, X} from 'lucide-vue-next'
import {busy, error, isNative, notice} from '../services/native'
import {nameDraft} from '../services/nameDraft'
import CreeSelect from './CreeSelect.vue'
import HelpTip from './HelpTip.vue'

type Entry = {name:string, code:string}
type Library = {entries:Entry[], revision:string}
type Preview = {entries:Entry[], duplicates:number, ambiguous:number}
type Action = 'edit'|'export'|'remove'|'select'|'list'
const state=ref<Library>({entries:[], revision:''})
const action=ref<Action>('list')
const draft=ref(''), checked=ref<Preview|null>(null), previous=ref<Entry|null>(null)
const selected=ref(new Set<string>()), query=ref(''), limit=ref(30)
const loading=ref(false), format=ref('tsv')
const formats=['tsv','csv','txt'].map(value=>({value,label:value.toUpperCase()}))
const inactive=computed(()=>!isNative||busy.value||loading.value)
const key=(v:Entry)=>v.name+'\t'+v.code
const plain=(s:string)=>s.toLowerCase().replace(/[üǖǘǚǜ]/g,'v').normalize('NFD').replace(/[\u0300-\u036f\s']/g,'')
const indexed=computed(()=>state.value.entries.map(item=>({
  item, code:plain(item.code), initials:item.code.split(' ').map(s=>plain(s)[0]).join('')
})))
const results=computed(()=>{
  const search=plain(query.value)
  return indexed.value.filter(r=>!search||r.item.name.includes(search)||r.code.includes(search)||r.initials.startsWith(search))
})
const removeList=computed(()=>state.value.entries.filter(v=>selected.value.has(key(v))))
const matchingSelected=computed(()=>results.value.length>0 && results.value.every(v=>selected.value.has(key(v.item))))
const currentKeys=computed(()=>new Set(state.value.entries.map(key)))
const existing=computed(()=>checked.value?.entries.filter(v=>currentKeys.value.has(key(v))&&key(v)!==(previous.value&&key(previous.value))).length??0)
const added=computed(()=>(checked.value?.entries.length??0)-existing.value)
const duplicates=computed(()=>existing.value+(checked.value?.duplicates??0))
watch(query,()=>{limit.value=30})
function choose(item:Entry){
  const id=key(item)
  if(selected.value.has(id)) selected.value.delete(id)
  else selected.value.add(id)
}
function chooseAll(){
  const clear=matchingSelected.value
  for(const row of results.value){
    if(clear)selected.value.delete(key(row.item))
    else selected.value.add(key(row.item))
  }
}
function end(){
  draft.value='';checked.value=null;previous.value=null
  selected.value.clear();action.value='list'
}
function fail(e:unknown){error.value=String(e);notice.value=''}
async function load(){
  if(!isNative||loading.value)return
  loading.value=true
  try{state.value=await invoke<Library>('list_names');error.value=''}
  catch(e){fail(e)}
  finally{loading.value=false}
}
function start(item?:Entry, contents=''){
  end()
  action.value='edit'
  previous.value=item??null
  draft.value=item?key(item):contents
}
async function validate(){
  if(inactive.value||!draft.value.trim())return
  loading.value=true
  try{
    const result=await invoke<Preview>('preview_names',{text:draft.value})
    if(previous.value && result.entries.length!==1)throw Error('编辑一次只能修改一条姓名')
    draft.value=result.entries.map(key).join('\n')
    checked.value=result
    error.value=''
  }catch(e){fail(e)}
  finally{loading.value=false}
}
async function pick(){
  if(inactive.value)return
  loading.value=true
  try{
    const raw=await invoke<string|null>('pick_names')
    if(raw===null)return
    start(undefined,raw)
  }catch(e){fail(e);return}
  finally{loading.value=false}
  await validate()
}
async function save(remove=false){
  if(inactive.value||(!remove&&(!checked.value||!added.value)))return
  loading.value=true
  const old=remove?removeList.value:(previous.value?[previous.value]:[])
  const add=remove?[]:checked.value?.entries??[]
  const count=remove?old.length:added.value
  try{
    state.value=await invoke<Library>('save_names',{revision:state.value.revision,add,remove:old})
    end();query.value='';error.value=''
    notice.value=(remove?'已删除 ':'已保存 ')+count+' 条，请点右上角应用'
  }catch(e){fail(e)}finally{loading.value=false}
}
async function exportNames(){
  if(inactive.value)return
  loading.value=true
  try{
    if(await invoke<boolean>('export_names',{format:format.value})){
      end();error.value='';notice.value='姓名库已导出'
    }
  }catch(e){fail(e)}finally{loading.value=false}
}
async function takeDraft(){
  if(!nameDraft.value||loading.value)return
  const value=nameDraft.value
  nameDraft.value=''
  start(undefined,value)
  await validate()
}
watch(nameDraft,takeDraft)
onMounted(async()=>{await load();await takeDraft()})
</script>

<template>
<div class="page-heading personal-heading">
  <div class="field-label">{{state.entries.length}} 条<HelpTip text="姓名只保存在本机。允许一个姓名有多种读音。输入 /rm 再打全拼，可以专门找人名。"/></div>
  <div v-if="action==='list'" class="row-actions">
    <button class="icon-button" title="新增或粘贴姓名" aria-label="新增或粘贴姓名" :disabled="inactive||!state.revision" @click="start()"><Plus :size="19"/></button>
    <button class="icon-button" title="导入姓名" aria-label="导入姓名" :disabled="inactive||!state.revision" @click="pick"><Upload :size="17"/></button>
    <button class="icon-button" title="导出姓名" aria-label="导出姓名" :disabled="inactive||!state.entries.length" @click="action='export'"><Download :size="17"/></button>
    <button class="icon-button" title="批量选择" aria-label="批量选择" :disabled="inactive||!state.entries.length" @click="action='select'"><CheckSquare :size="17"/></button>
    <button class="icon-button" title="刷新姓名库" aria-label="刷新姓名库" :disabled="inactive" @click="load"><RefreshCw :size="16"/></button>
  </div>
  <div v-else-if="action==='select'" class="row-actions">
    <button :disabled="inactive||!results.length" @click="chooseAll">{{matchingSelected?'取消全选':'全选当前结果'}}</button>
    <button class="primary" :disabled="inactive||!selected.size" @click="action='remove'">删除 {{selected.size}} 条</button>
    <button class="icon-button" aria-label="取消" :disabled="inactive" @click="end"><X :size="17"/></button>
  </div>
</div>
<div v-if="action==='edit'" class="panel phrase-edit names-form">
  <label class="field-label" for="name-lines">{{previous?'编辑姓名':'添加姓名'}}<HelpTip text="每行一个姓名。用空格隔开姓名和拼音，例如 张行 zhang hang。修改读音后再检查一次。"/></label>
  <textarea id="name-lines" v-model="draft" :disabled="inactive" :rows="previous?2:5" placeholder="输入姓名或粘贴名单，每行一个" spellcheck="false" @input="checked=null"/>
  <div v-if="checked" class="summary">
    <span>{{previous?'修改':'新增'}} {{added}} 条</span><span v-if="duplicates">重复 {{duplicates}} 条</span>
    <span v-if="checked.ambiguous">请核对 {{checked.ambiguous}} 条多音字读音</span>
  </div>
  <div class="row-actions">
    <button v-if="!checked" class="primary" :disabled="inactive||!draft.trim()" @click="validate">检查读音</button>
    <button v-else class="primary" :disabled="inactive||!added||!state.revision" @click="save()">保存</button>
    <button :disabled="inactive" @click="end">取消</button>
  </div>
</div>
<div v-else-if="action==='export'" class="panel names-export">
  <div class="setting"><span>导出全部 {{state.entries.length}} 条姓名和拼音</span>
    <CreeSelect :model-value="format" :options="formats" label="导出格式" @update:model-value="v=>format=String(v)"/>
  </div>
  <div class="row-actions"><button class="primary" :disabled="inactive" @click="exportNames">导出到文件</button><button :disabled="inactive" @click="end">取消</button></div>
</div>
<div v-else-if="action==='remove'" class="panel confirm-row">
  <span>{{selected.size===1?'删除 '+removeList[0]?.name+' 的这条读音？':'删除所选的 '+selected.size+' 条姓名记录？'}}</span>
  <button class="primary" :disabled="inactive||!selected.size" @click="save(true)">删除</button>
  <button :disabled="inactive" @click="selected.size>1?action='select':end()">取消</button>
</div>
<template v-else>
  <div class="search"><Search :size="17"/><input v-model="query" placeholder="搜索姓名、拼音或首字母"/></div>
  <div class="panel names-list">
    <div v-for="{item} in results.slice(0,limit)" :key="key(item)" class="name-row">
      <button class="name-hit" :aria-pressed="action==='select'?selected.has(key(item)):undefined" :disabled="inactive" @click="action==='select'?choose(item):start(item)">
        <span><span>{{item.name}}</span><small>{{item.code}}</small></span>
        <CheckSquare v-if="action==='select'" :class="{off:!selected.has(key(item))}" :size="17"/>
        <Pencil v-else :size="16"/>
      </button>
      <button v-if="action!=='select'" class="icon-button" :aria-label="'删除 '+item.name" :disabled="inactive" @click="selected.add(key(item));action='remove'"><Trash2 :size="16"/></button>
    </div>
    <p v-if="!results.length" class="empty">{{loading?'正在读取…':query?'没有找到姓名':'还没有添加姓名'}}</p>
    <button v-if="results.length>limit" class="more" @click="limit+=30">显示更多</button>
  </div>
</template>
</template>

<style scoped>
.names-form .row-actions,.names-export .row-actions{justify-content:flex-end;gap:12px}
.names-export .row-actions{padding-block:12px}
.summary{display:flex;flex-wrap:wrap;gap:12px;color:var(--muted);font-size:13px}
.names-list{margin-top:12px;padding-inline:0;overflow:hidden}
.name-row{display:flex;align-items:stretch;padding:6px;position:relative}
.name-row+.name-row::before{content:"";position:absolute;inset:0 22px auto;height:1px;background:var(--line)}
.name-hit{display:flex;align-items:center;text-align:left;flex:1;justify-content:space-between;gap:12px;padding:9px 16px;min-width:0;border-radius:var(--radius-control);min-height:56px}
.name-hit:not(:disabled):hover{background:var(--hover);transform:none}
.name-hit[aria-pressed="true"]{background:var(--selected);color:var(--accent)}
.name-hit small{display:block;color:var(--muted);overflow-wrap:anywhere}
.name-hit svg{flex:none;color:var(--muted)}
.name-hit .off{opacity:.35}
.name-row>.icon-button{margin-inline:4px 6px;align-self:center}
.personal-heading{flex-wrap:wrap;gap:8px}
</style>
