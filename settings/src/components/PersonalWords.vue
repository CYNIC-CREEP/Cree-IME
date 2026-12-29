<script setup lang="ts">
import {computed,nextTick,onMounted,onUnmounted,ref,shallowRef,watch} from 'vue'
import {Download,FileText,Pencil,Plus,Search,Settings2,Trash2,Upload,X} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import {isNative,busy,error,notice} from '../services/native'
import {openQuickWord,quickWordRevision} from '../services/quickWord'
import {useUpgradeDraft} from '../services/upgradeGuard'
import {plainCode,wordMatches} from '../services/vocabulary'
import CreeSelect from './CreeSelect.vue'
import CreeSwitch from './CreeSwitch.vue'
import HelpTip from './HelpTip.vue'

type Word={word:string,code:string,weight:number}
type Pack={id:number,name:string,enabled:boolean,priority:number,count:number}
type Preview={added:number,duplicates:number,total:number,converted:number,ambiguous:number,examples:string[]}
type Page={rows:Word[],total:number}
type Mode='list'|'import'|'edit'|'remove'|'group'|'remove-group'

const words=shallowRef<Word[]>([]),packs=ref<Pack[]>([])
const source=ref<number|'personal'>('personal')
const group=computed(()=>packs.value.find(p=>p.id===source.value))
const options=computed(()=>[
  {value:'personal',label:'个人词条（'+words.value.length+'）'},
  ...packs.value.map(p=>({value:p.id,label:p.name+'（'+p.count+'）'+(p.enabled?'':' 已停用')}))
])
const mode=ref<Mode>('list'),query=ref(''),limit=ref(30)
const page=ref<Page|null>(null),offset=ref(0),searching=ref(false)
const loading=ref(false),working=ref(false)
const inactive=computed(()=>!isNative||busy.value||loading.value||working.value)
const editor=ref<HTMLElement>()
const text=ref(''),separate=ref(false),name=ref(''),checked=ref<Preview|null>(null)
const original=ref<Word>(),draft=ref<Word>({word:'',code:'',weight:100})
const priority=ref(1),enabled=ref(true),renaming=ref('')
const levels=Array.from({length:5},(_,i)=>({value:i+1,label:(i+1)+'×'}))
useUpgradeDraft('personal',()=>mode.value==='import'||mode.value==='edit'||mode.value==='group',()=>{
 if(working.value||loading.value)throw Error()
 const id=source.value
 switch(mode.value){
  case 'edit':return {mode:'edit' as const,id,original:original.value,word:draft.value}
  case 'group':return {mode:'group' as const,id,name:renaming.value,enabled:enabled.value,priority:priority.value}
  case 'import':return {mode:'import' as const,id,text:text.value,separate:separate.value,name:name.value}
  default:throw Error()
 }
},async data=>{
 await initialLoad
 if(data.id!=='personal'&&!packs.value.some(p=>p.id===data.id))throw Error()
 choose(data.id)
 switch(data.mode){
  case 'edit':original.value=data.original;draft.value=data.word;break
  case 'group':renaming.value=data.name;enabled.value=data.enabled;priority.value=data.priority;break
  case 'import':
   text.value=data.text;separate.value=data.separate;name.value=data.name
   checked.value=null
   break
  default:throw Error()
 }
 open(data.mode)
})

// Keep the single personal list fast. Imported groups stay paged on disk.
const local=computed(()=>{
 const q=query.value.trim().toLowerCase()
 if(!q)return words.value
 const code=plainCode(q)
 return words.value.filter(w=>wordMatches(w,q,code))
})
const rows=computed(()=>group.value?page.value?.rows??[]:local.value.slice(0,limit.value))
let epoch=0
let timer:ReturnType<typeof setTimeout>|undefined
function message(e:unknown){error.value=String(e);notice.value=''}
async function browse(start=0){
 clearTimeout(timer)
 const current=++epoch,id=group.value?.id
 if(id==null){searching.value=false;page.value=null;return}
 searching.value=true
 try{
  const result=await invoke<Page>('search_pack',{id,query:query.value.trim(),offset:start})
  if(current!==epoch)return
  // A deletion on the final page may leave its old offset outside the list.
  if(start>0&&start>=result.total){await browse(Math.max(0,start-100));return}
  page.value=result;offset.value=start
 }catch(e){if(current===epoch){page.value=null;message(e)}}
 finally{if(current===epoch)searching.value=false}
}
function changeQuery(){
 limit.value=30
 if(!group.value)return
 clearTimeout(timer);epoch++;searching.value=true;page.value=null
 timer=setTimeout(()=>void browse(),250)
}
function choose(value:string|number){
 if(mode.value!=='list')return
 source.value=typeof value==='number'?value:'personal'
 query.value='';limit.value=30;offset.value=0;page.value=null
 void browse()
}
async function load(){
 if(!isNative)return
 loading.value=true
 try{
  words.value=await invoke<Word[]>('personal_words')
  packs.value=await invoke<Pack[]>('list_packs')
  if(source.value!=='personal'&&!group.value)choose('personal')
  if(group.value)await browse(offset.value)
 }catch(e){message(e)}
 finally{loading.value=false}
}
let initialLoad:Promise<void>
onMounted(()=>{initialLoad=load()})
onUnmounted(()=>{clearTimeout(timer);epoch++})
watch(quickWordRevision,async()=>{
 if(mode.value==='list')choose('personal')
 await load()
})
watch([text,separate,name],()=>checked.value=null)
function reset(){
 mode.value='list';text.value='';name.value='';separate.value=false;checked.value=null
 original.value=undefined
}
function open(next:Mode){
 mode.value=next
 void nextTick(()=>{
  editor.value?.scrollIntoView({block:'nearest'})
  editor.value?.querySelector<HTMLElement>('textarea,input')?.focus({preventScroll:true})
 })
}
async function run(fn:()=>Promise<void>){
 if(inactive.value)return
 working.value=true;error.value='';notice.value=''
 try{await fn()}catch(e){message(e)}
 finally{working.value=false}
}
function pick(){
 void run(async()=>{
  const input=await invoke<string|null>('read_import')
  if(input==null)return
  text.value=input;open('import')
 })
}
function saveImport(){
 void run(async()=>{
  if(!checked.value){
   checked.value=await invoke<Preview>(separate.value?'inspect_pack':'inspect_import',{text:text.value})
   return
  }
  if(!checked.value.added)return
  if(separate.value){
   const next=await invoke<Pack[]>('import_pack',{name:name.value.trim(),text:text.value})
   const created=next.find(p=>p.name===name.value.trim())
   packs.value=next
   reset();choose(created?.id??'personal')
   notice.value='分组已导入，请点右上角应用'
  }else{
   const result=await invoke<Preview>('import_words',{text:text.value})
   reset();choose('personal');await load()
   notice.value='已添加 '+result.added+' 条，跳过 '+result.duplicates+' 条重复项，请点右上角应用'
  }
 })
}
function editWord(w:Word,remove=false){
 original.value=w;draft.value={...w};open(remove?'remove':'edit')
}
function changeWord(remove:boolean){
 void run(async()=>{
  const old=original.value
  if(!old)return
  await invoke('edit_word',{id:group.value?.id??null,oldWord:old.word,oldCode:old.code,...draft.value,remove})
  reset();await load()
  notice.value=remove?'已删除，请点右上角应用':'已保存，请点右上角应用'
 })
}
function editGroup(){
 const g=group.value
 if(!g)return
 renaming.value=g.name;enabled.value=g.enabled;priority.value=g.priority
 open('group')
}
function saveGroup(){
 void run(async()=>{
  const g=group.value
  if(!g)return
  if(renaming.value.trim()!==g.name){
   await invoke('rename_pack',{id:g.id,name:renaming.value.trim()})
   g.name=renaming.value.trim()
  }
  if(enabled.value!==g.enabled||priority.value!==g.priority){
   packs.value=await invoke<Pack[]>('update_pack',{id:g.id,enabled:enabled.value,priority:priority.value})
   notice.value='已更新分组，请点右上角应用'
  }else notice.value='已保存分组'
  reset()
 })
}
function removeGroup(){
 void run(async()=>{
  if(!group.value)return
  packs.value=await invoke<Pack[]>('delete_pack',{id:group.value.id})
  reset();choose('personal');notice.value='已删除分组，请点右上角应用'
 })
}
function exportWords(){
 void run(async()=>{
  const ok=group.value?await invoke<boolean>('export_pack',{id:group.value.id}):await invoke<boolean>('export_words')
  if(ok)notice.value='已导出'
 })
}
</script>
<template>
<section aria-label="个人词库">
 <div class="page-heading personal-heading">
  <CreeSelect v-if="packs.length" :model-value="source" :options="options" :searchable="packs.length>6"
    label="选择词条分组" :disabled="inactive||mode!=='list'" @update:model-value="choose"/>
  <span v-else>{{words.length}} 条</span>
  <div v-if="mode==='list'" class="row-actions">
   <button v-if="group" class="icon-button" title="分组设置" aria-label="分组设置" :disabled="inactive" @click="editGroup"><Settings2 :size="18"/></button>
   <button v-else class="icon-button" title="快速造词" aria-label="快速造词" :disabled="inactive" @click="openQuickWord"><Plus :size="19"/></button>
   <button class="icon-button" title="批量粘贴" aria-label="批量粘贴" :disabled="inactive" @click="open('import')"><FileText :size="18"/></button>
   <button class="icon-button" title="导入文件" aria-label="导入文件" :disabled="inactive" @click="pick"><Upload :size="18"/></button>
   <button class="icon-button" title="导出当前词条" aria-label="导出当前词条" :disabled="inactive||!(group?group.count:words.length)" @click="exportWords"><Download :size="18"/></button>
  </div>
 </div>
 <div v-if="mode!=='list'" ref="editor" class="panel phrase-edit personal-edit">
  <template v-if="mode==='import'">
   <span class="field-label">批量导入<HelpTip text="支持 SCEL、单个 Rime YAML 词表和 UTF-8 TXT、TSV。每行的词语、全拼和可选权重用制表符隔开。"/></span>
   <textarea v-model="text" :disabled="inactive" rows="5" aria-label="待导入词条" placeholder="你好&#9;nǐ hǎo&#9;100"/>
   <div class="setting import-choice">
    <span class="field-label">保存为分组<HelpTip text="默认合并到个人词条。建成分组后，可以单独开关、调整权重和删除这批词。"/></span>
    <CreeSwitch v-model="separate" label="保存为分组" :disabled="inactive"/>
   </div>
   <input v-if="separate" v-model="name" maxlength="60" aria-label="新分组名称" placeholder="分组名称" :disabled="inactive"/>
   <template v-if="checked">
    <span>{{separate?'新建分组':'合并到个人词条'}}，新增 {{checked.added}} 条，重复 {{checked.duplicates}} 条</span>
    <small v-if="checked.converted">已转换 {{checked.converted}} 条拼音</small>
    <small v-if="checked.ambiguous" class="danger">有 {{checked.ambiguous}} 个多音字，请核对读音</small>
    <small v-for="sample in checked.examples" :key="sample">{{sample}}</small>
   </template>
   <div class="row-actions">
    <button :disabled="inactive" @click="reset">取消</button>
    <button class="primary" :disabled="inactive||!text.trim()||(separate&&!name.trim())||checked?.added===0" @click="saveImport">{{checked?'确认导入':'校验词库'}}</button>
   </div>
  </template>
  <template v-else-if="mode==='edit'">
   <label>词语<input v-model="draft.word" :disabled="inactive" maxlength="64"/></label>
   <label>拼音<input v-model="draft.code" placeholder="每个字的带调拼音用空格隔开" :disabled="inactive"/></label>
   <label>权重<input v-model.number="draft.weight" type="number" min="1" max="100000" :disabled="inactive"/></label>
   <div class="row-actions"><button :disabled="inactive" @click="reset">取消</button><button class="primary" :disabled="inactive||!draft.word.trim()||!draft.code.trim()" @click="changeWord(false)">保存</button></div>
  </template>
  <template v-else-if="mode==='group'&&group">
   <label>分组名称<input v-model="renaming" maxlength="60" :disabled="inactive"/></label>
   <div class="setting"><span>启用分组</span><CreeSwitch v-model="enabled" label="启用分组" :disabled="inactive"/></div>
   <div class="setting"><span>权重倍数</span><CreeSelect :model-value="priority" :options="levels" label="权重倍数" :disabled="inactive" @update:model-value="priority=Number($event)"/></div>
   <div class="row-actions">
    <button class="icon-button drop" title="删除分组" aria-label="删除分组" :disabled="inactive" @click="open('remove-group')"><Trash2 :size="17"/></button>
    <button :disabled="inactive" @click="reset">取消</button>
    <button class="primary" :disabled="inactive||!renaming.trim()" @click="saveGroup">保存</button>
   </div>
  </template>
  <template v-else-if="mode==='remove-group'&&group">
   <span>删除「{{group.name}}」和其中的 {{group.count}} 条词语？</span>
   <div class="row-actions"><button :disabled="inactive" @click="open('group')">取消</button><button class="primary" :disabled="inactive" @click="removeGroup">确认删除</button></div>
  </template>
  <template v-else-if="mode==='remove'">
   <span>从「{{group?.name??'个人词条'}}」删除「{{original?.word}}」？</span>
   <div class="row-actions"><button :disabled="inactive" @click="reset">取消</button><button class="primary" :disabled="inactive" @click="changeWord(true)">确认删除</button></div>
  </template>
 </div>
 <template v-else>
  <form class="search" @submit.prevent="group&&browse()">
   <Search :size="17"/><input v-model="query" maxlength="256" :placeholder="group?'搜索词语或带调拼音':'搜索词语或拼音'" aria-label="搜索个人词库" @input="changeQuery"/>
   <button v-if="query" type="button" aria-label="清空搜索" @click="query='';changeQuery()"><X :size="16"/></button>
  </form>
  <div class="panel personal-list">
   <p v-if="loading||searching" class="empty">正在读取…</p>
   <template v-else>
    <div v-for="word in rows" :key="word.word+' '+word.code" class="vocab-row">
     <button class="vocab-hit" :disabled="inactive" :aria-label="'编辑 '+word.word" @click="editWord(word)">
      <span>{{word.word}}<small>{{word.code}}，{{word.weight}}</small></span><Pencil :size="16"/>
     </button>
     <button class="icon-button vocab-actions" :aria-label="'删除 '+word.word" :disabled="inactive" @click="editWord(word,true)"><Trash2 :size="16"/></button>
    </div>
    <p v-if="!rows.length" class="empty">{{query?'没有匹配结果':'还没有添加词条'}}</p>
    <div v-if="group&&page&&page.total>100" class="row-actions dict-pagination">
     <button :disabled="!offset" @click="browse(offset-100)">上一页</button>
     <small>{{offset+1}}–{{offset+rows.length}} / {{page.total}}</small>
     <button :disabled="offset+100>=page.total" @click="browse(offset+100)">下一页</button>
    </div>
    <button v-else-if="!group&&limit<local.length" class="more" @click="limit+=30">显示更多</button>
   </template>
  </div>
 </template>
</section>
</template>
<style scoped>
.personal-heading{flex-wrap:wrap;gap:8px;min-height:36px}
.personal-heading .cree-select{min-width:0;max-width:100%;width:232px}
.personal-heading .cree-select :deep(.select-trigger){max-width:100%;width:100%}
.personal-edit label{display:grid;gap:6px;font-size:13px;color:var(--muted)}
.personal-edit label input{color:var(--ink);font-size:14px}
.personal-edit .setting{min-height:48px;padding:0;border:0}
.personal-edit .row-actions{justify-content:flex-end;gap:16px}
.drop{margin-right:auto}
.personal-list{margin-top:12px}
.personal-list .vocab-row{min-height:68px}
.vocab-hit{display:flex;justify-content:space-between}
.vocab-hit span{overflow-wrap:anywhere}
.vocab-hit small{display:block;color:var(--muted)}
.vocab-hit svg{flex:none;color:var(--muted)}
.dict-pagination{padding-block:12px}
</style>
