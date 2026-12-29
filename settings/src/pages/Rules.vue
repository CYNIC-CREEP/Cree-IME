<script setup lang="ts">
import {useUpgradeDraft} from '../services/upgradeGuard'
import {ref,computed,watch,nextTick} from 'vue'
import {Plus,Pencil,X,Search,FolderOpen,AppWindow,Trash2,RefreshCw} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import {status,isNative,act,busy,error} from '../services/native'
import RuleFields,{type Draft} from '../components/RuleFields.vue'
const editing=ref(false),name=ref(''),original=ref(''),query=ref(''),mode=ref('running'),apps=ref<{name:string,path:string}[]>([]),appQuery=ref(''),loading=ref(false),remove=ref('')
const defaults=():Draft=>({english:false,punctuation:'default',preedit:'default',completion:'default',theme:'default'})
const draft=ref<Draft>(defaults()),compatLoading=ref(false),compatReady=ref(false)
let saved=defaults(),compatRequest=0
useUpgradeDraft('rules',()=>editing.value,()=>{
 if(compatLoading.value||!compatReady.value)throw Error()
 return {app:name.value,original:original.value,values:draft.value}
},async data=>{
 const previous=data.original
 if(previous&&!Object.hasOwn(status.value?.rules??{},previous))throw Error()
 await edit(previous,status.value?.rules[previous])
 if(!editing.value||!compatReady.value)throw Error()
 name.value=data.app;mode.value='manual';draft.value=data.values
})
async function revealRule(n:string){
 await nextTick()
 document.getElementById('rule-editor-'+n)?.scrollIntoView({block:'nearest',behavior:window.matchMedia('(prefers-reduced-motion: reduce)').matches?'auto':'smooth'})
}
function close(){
 ++compatRequest
 editing.value=false;remove.value='';compatLoading.value=false;compatReady.value=false
}
async function edit(n='',english=false){
 if(busy.value)return
 const leaving=editing.value&&original.value===n
 close()
 if(leaving)return
 const request=++compatRequest
 name.value=n;original.value=n;editing.value=true;mode.value=n?'manual':'running'
 saved={...defaults(),english};draft.value={...saved}
 if(!n){appQuery.value='';compatReady.value=true;void load();return}
 compatLoading.value=true;void revealRule(n)
 try{
   const values=await invoke<Omit<Draft,'english'>>('app_options',{name:n})
   if(request!==compatRequest)return
   saved={...values,english};draft.value={...saved}
   compatReady.value=true
 }catch(e){if(request===compatRequest)error.value=String(e)}
 finally{
   if(request===compatRequest){compatLoading.value=false;void revealRule(n)}
 }
}
function confirmRemove(n:string){
 const leaving=remove.value===n
 close()
 if(!leaving){remove.value=n;void revealRule(n)}
}
const friendly:Record<string,string>={'chrome.exe':'Chrome','msedge.exe':'Edge','cmd.exe':'命令提示符','code.exe':'VS Code','cursor.exe':'Cursor','datagrip64.exe':'DataGrip','idea64.exe':'IntelliJ IDEA','pycharm64.exe':'PyCharm','studio64.exe':'Android Studio','powershell.exe':'Windows PowerShell','pwsh.exe':'PowerShell','windowsterminal.exe':'Windows Terminal','wechat.exe':'微信','weixin.exe':'微信','typora.exe':'Typora','notepad.exe':'记事本','notepad++.exe':'Notepad++'}
const filtered=computed(()=>Object.entries(status.value?.rules??{}).filter(([n])=>(n+' '+(friendly[n]??'')).toLowerCase().includes(query.value.trim().toLowerCase())))
const matches=computed(()=>apps.value.filter(a=>a.name.includes(appQuery.value.toLowerCase())).slice(0,50))
const duplicate=computed(()=>!original.value&&Object.hasOwn(status.value?.rules??{},name.value.trim().toLowerCase()))
const icons=ref<Record<string,string>>({}), attempted=new Set<string>(),scanning=ref(false)
try{const cached=JSON.parse(localStorage.getItem('cree-app-icons')??'{}') as Record<string,unknown>;icons.value=Object.fromEntries(Object.entries(cached).filter(([,v])=>typeof v==='string'&&v.startsWith('data:image/png;base64,iVBORw0KGgo')&&v.length<32768).slice(0,100)) as Record<string,string>}catch{}
watch(icons,v=>{try{localStorage.setItem('cree-app-icons',JSON.stringify(Object.fromEntries(Object.entries(v).slice(-100))))}catch{} })
async function getIcons(names:string[]){if(!isNative)return;const batch=[...new Set(names)].filter(n=>!attempted.has(n)&&!icons.value[n]).slice(0,50);if(!batch.length)return;batch.forEach(n=>attempted.add(n));try{const data=await invoke<Record<string,string>>('app_icons',{names:batch});icons.value={...icons.value,...data}}catch{batch.forEach(n=>attempted.delete(n))}}
watch(filtered,v=>void getIcons(v.map(([n])=>n)),{immediate:true})
watch(matches,v=>void getIcons(v.map(a=>a.name)))
async function load(){if(!isNative||loading.value)return;loading.value=true;try{apps.value=await invoke('running_apps')}catch(e){error.value=String(e)}finally{loading.value=false}}
async function pick(){const request=compatRequest;try{const n=await invoke<{name:string,icon:string|null}|null>('choose_exe_icon');if(request!==compatRequest)return;if(n){if(original.value&&n.name!==original.value){error.value='请选择与当前规则同名的 EXE';return}name.value=n.name;if(n.icon)icons.value={...icons.value,[n.name]:n.icon};mode.value='manual'}}catch(e){error.value=String(e)}}
async function refreshIcons(){if(scanning.value)return;scanning.value=true;try{attempted.clear();await getIcons(Object.keys(status.value?.rules??{}));}finally{scanning.value=false}}
async function save(){
 if(!compatReady.value||compatLoading.value||busy.value||duplicate.value)return
 const request=compatRequest,snapshot={...draft.value},app=name.value.trim()
 const changes:Record<string,string>={}
 for(const field of ['preedit','completion','punctuation','theme'] as const){
   if(saved[field]!==snapshot[field])changes[field]=snapshot[field]
 }
 if(await act('set_app_rule',{name:app,english:snapshot.english,changes},'已保存，点击右上角应用后生效')&&request===compatRequest)close()
}
async function del(){
 if(await act('remove_app_rule',{name:remove.value},'已删除，点击右上角应用后生效'))close()
}
</script>
<template><section class="page" @keydown.esc="!busy&&!$event.defaultPrevented&&close()"><div class="page-heading"><h1>规则</h1><div class="row-actions"><button class="icon-button" title="新增规则" aria-label="新增规则" :disabled="!isNative||busy" @click="edit()"><Plus/></button><button class="icon-button" title="重新查找缺失图标" aria-label="重新查找图标" :disabled="scanning||busy||!isNative" @click="refreshIcons"><RefreshCw :size="17"/></button></div></div>
<div class="search"><Search :size="17"/><input v-model="query" placeholder="搜索应用"/></div>
<div v-if="editing&&!original" class="panel phrase-edit new-rule">
 <div class="segment">
  <button :class="{selected:mode==='running'}" :disabled="busy" @click="if(mode!=='running'){name='';appQuery='';mode='running';load()}">正在运行</button>
  <button :disabled="busy" @click="pick"><FolderOpen :size="16"/>选择 EXE</button>
  <button :disabled="busy" :class="{selected:mode==='manual'}" @click="mode='manual'">手动</button>
 </div>
 <div v-if="mode==='running'">
  <div class="search"><Search :size="16"/><input v-model="appQuery" aria-label="筛选进程" placeholder="筛选进程" :disabled="busy" @input="name=''"/></div>
  <div class="process-list">
   <button v-for="a in matches" :key="a.name" :class="{selected:name===a.name}" :title="a.path" :disabled="busy" @click="name=a.name"><img v-if="icons[a.name]" :src="icons[a.name]" class="app-icon" alt=""/><AppWindow v-else :size="18"/>{{a.name}}</button>
   <small v-if="loading">正在读取…</small><small v-else-if="!matches.length">没有匹配进程</small>
  </div>
 </div>
 <input v-if="mode==='manual'" v-model="name" aria-label="进程名" placeholder="进程名，例如 code.exe" :disabled="busy"/>
 <span v-if="duplicate" class="danger">规则已存在，请编辑原规则。</span>
 <RuleFields v-model="draft" :disabled="!name.trim()||duplicate" @save="save" @cancel="close"/>
</div>
<div class="panel rule-list">
 <div v-for="[n,v] in filtered" :key="n" class="rule-group">
  <div class="setting">
   <span class="rule-app" :title="n">
    <img v-if="icons[n]" :src="icons[n]" class="app-icon" alt=""/><AppWindow v-else :size="18"/>
    <span class="rule-name"><strong>{{friendly[n]??n}}</strong><small v-if="n==='wechat.exe'||n==='weixin.exe'">{{n}}</small></span>
   </span>
   <div class="row-actions">
    <span class="pill">{{v?'英文':'中文'}}</span>
    <button class="icon-button" title="编辑规则" :aria-label="'编辑 '+n" :aria-expanded="editing&&original===n" :class="{selected:editing&&original===n}" :disabled="!isNative||busy" @click="edit(n,v)"><Pencil :size="17"/></button>
    <button class="icon-button" title="删除规则" :aria-label="'删除 '+n" :disabled="!isNative||busy" @click="confirmRemove(n)"><Trash2 :size="17"/></button>
   </div>
  </div>
  <Transition name="fade"><div v-if="editing&&original===n" :id="'rule-editor-'+n" class="rule-editor">
   <div class="editor-heading"><span>{{n}}</span><button class="icon-button" title="更新应用图标" aria-label="更新应用图标" :disabled="busy" @click="pick"><FolderOpen :size="17"/></button></div>
   <div v-if="compatLoading">正在读取应用规则…</div>
   <div v-else-if="!compatReady" class="editor-field" role="alert">读取失败<button class="primary" @click="close();edit(n,v)">重试</button></div>
   <RuleFields v-else v-model="draft" @save="save" @cancel="close"/>
  </div></Transition>
  <Transition name="fade"><div v-if="remove===n" :id="'rule-editor-'+n" class="rule-editor">
   <div class="editor-field">
    <span>删除 {{n}} 的语言、标点和其他应用设置？</span>
    <div class="row-actions"><button class="icon-button cancel-edit" aria-label="取消" title="取消" :disabled="busy" @click="close"><X :size="18"/></button><button class="primary" :disabled="busy" @click="del">删除</button></div>
   </div>
  </div></Transition>
 </div>
 <p v-if="!filtered.length" class="empty">没有匹配规则</p>
</div>
</section></template>
<style scoped>
.rule-group:not(:last-child){border-bottom:1px solid var(--line)}
.rule-group>.setting{border:0;gap:8px}
.rule-editor{--panel-gutter:16px;--radius-card:20px;padding:8px var(--panel-gutter);margin:0 0 12px;border:1px solid var(--line);border-radius:20px;scroll-margin:12px;background:color-mix(in srgb,var(--bg) 62%,var(--paper))}
.new-rule,.rule-editor{--rule-action-gap:16px;padding-bottom:var(--rule-action-gap)}
.editor-heading,.editor-field{display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:8px;min-width:0;overflow-wrap:anywhere}
.editor-heading{color:var(--muted);font-size:13px}
.editor-heading span,.editor-field span{min-width:0;flex:1}
.new-rule>.segment{flex-wrap:wrap}
.new-rule .search input{border:0;background:transparent;padding:0;box-shadow:none}
.new-rule .search:focus-within{border-color:var(--accent)}
@media(max-width:610px){.rule-editor{--panel-gutter:12px}.rule-app{min-width:105px}.rule-group>.setting>.row-actions{margin-left:auto}}
</style>
