<script setup lang="ts">
import {ref,computed,watch,nextTick} from 'vue'
import {Plus,Pencil,Check,X,Search,FolderOpen,AppWindow,Trash2} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import {status,isNative,act,busy,error} from '../services/native'
import CreeSelect from '../components/CreeSelect.vue'
const editing=ref(false),name=ref(''),english=ref(false),original=ref(''),query=ref(''),mode=ref('running'),apps=ref<{name:string,path:string}[]>([]),appQuery=ref(''),loading=ref(false),remove=ref('')
const compatibility=ref('default'),compatName=ref(''),appCompletion=ref('default'),appTheme=ref('default'),compatLoading=ref(false),compatReady=ref(false)
const preeditOptions=[{label:'跟随全局',value:'default'},{label:'行内预编辑',value:'inline'},{label:'独立候选窗',value:'external'}]
const completionOptions=[{label:'跟随全局',value:'default'},{label:'启用',value:'on'},{label:'关闭',value:'off'}]
const themeOptions=[{label:'跟随全局',value:'default'},{label:'浅色',value:'cree_light'},{label:'深色',value:'cree_dark'},{label:'自定义',value:'cree_custom'}]
let compatRequest=0
function closeCompatibility(){++compatRequest;compatName.value='';compatLoading.value=false;compatReady.value=false}
async function revealRule(n:string){await nextTick();document.getElementById('rule-editor-'+n)?.scrollIntoView({block:'nearest',behavior:window.matchMedia('(prefers-reduced-motion: reduce)').matches?'auto':'smooth'})}
async function showCompatibility(n:string){
  if(compatName.value===n){closeCompatibility();return}
  editing.value=false;remove.value='';closeCompatibility();const request=++compatRequest
  compatName.value=n;compatLoading.value=true;void revealRule(n)
  try{
    const [preedit,completion,theme]=await Promise.all([invoke<string>('app_preedit',{name:n}),invoke<string>('app_english_completion',{name:n}),invoke<string>('app_theme',{name:n})])
    if(request!==compatRequest)return
    compatibility.value=preedit;appCompletion.value=completion;appTheme.value=theme;compatReady.value=true
  }catch(e){if(request===compatRequest)error.value=String(e)}
  finally{if(request===compatRequest)compatLoading.value=false}
}
async function saveCompatibility(){
  if(!compatReady.value||compatLoading.value||busy.value)return
  const n=compatName.value,request=compatRequest,preedit=compatibility.value,completion=appCompletion.value,theme=appTheme.value
  if(await act('set_app_preedit',{name:n,mode:preedit},'已保存，请应用部署')&&await act('set_app_english_completion',{name:n,mode:completion},'已保存，请应用部署')&&await act('set_app_theme',{name:n,mode:theme},'已保存，请应用部署')&&request===compatRequest)closeCompatibility()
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
function edit(n='',v=false){closeCompatibility();remove.value='';if(n&&editing.value&&original.value===n){editing.value=false;return}name.value=n;original.value=n;english.value=v;editing.value=true;mode.value=n?'manual':'running';if(!n)void load();else void revealRule(n)}
async function pick(){try{const n=await invoke<{name:string,icon:string|null}|null>('choose_exe_icon');if(n){if(original.value&&n.name!==original.value){error.value='请选择与当前规则同名的 EXE';return}name.value=n.name;if(n.icon)icons.value={...icons.value,[n.name]:n.icon};mode.value='manual'}}catch(e){error.value=String(e)}}
async function refreshIcons(){if(scanning.value)return;scanning.value=true;try{attempted.clear();await getIcons(Object.keys(status.value?.rules??{}));}finally{scanning.value=false}}
async function save(){if(duplicate.value)return;if(await act('set_app_rule',{name:name.value,english:english.value},'已保存，请应用部署'))editing.value=false}
async function del(){if(await act('remove_app_rule',{name:remove.value},'已删除，请应用部署'))remove.value=''}
</script>
<template><section class="page"><div class="page-heading"><h1>规则</h1><div class="row-actions"><button class="icon-button" title="新增规则" :disabled="!isNative||busy" @click="edit()"><Plus/></button><button class="icon-button" title="重新查找缺失图标" aria-label="重新查找图标" :disabled="scanning" @click="refreshIcons"><AppWindow :size="17"/></button></div></div>
<div class="search"><Search :size="17"/><input v-model="query" placeholder="搜索应用"/></div>
<div v-if="editing&&!original" class="panel phrase-edit"><div v-if="!original" class="segment"><button :class="{selected:mode==='running'}" @click="mode='running';load()">正在运行</button><button @click="pick"><FolderOpen :size="16"/>选择 EXE</button><button :class="{selected:mode==='manual'}" @click="mode='manual'">手动</button></div><div v-if="mode==='running'&&!original"><div class="search"><Search :size="16"/><input v-model="appQuery" placeholder="筛选进程"/></div><div class="process-list"><button v-for="a in matches" :key="a.name" :class="{selected:name===a.name}" :title="a.path" @click="name=a.name"><img v-if="icons[a.name]" :src="icons[a.name]" class="app-icon" alt=""/><AppWindow v-else :size="18"/>{{a.name}}</button><small v-if="loading">正在读取…</small><small v-else-if="!matches.length">没有匹配进程</small></div></div><div class="row-actions rule-name-edit"><input v-model="name" placeholder="进程名，例如 code.exe" :readonly="!!original"/><button v-if="original" class="icon-button" title="定位应用 EXE 并更新图标" aria-label="定位应用 EXE" @click="pick"><FolderOpen :size="18"/></button></div><small v-if="duplicate" class="danger">规则已存在，请编辑原规则。</small><div class="row-actions"><div class="segment"><button :class="{selected:!english}" @click="english=false">中文</button><button :class="{selected:english}" @click="english=true">英文</button></div><button class="icon-button" title="保存" :disabled="!name.trim()||busy||duplicate" @click="save"><Check/></button><button class="icon-button" title="取消" @click="editing=false"><X/></button></div></div>
<div class="panel rule-list"><div v-for="[n,v] in filtered" :key="n" class="rule-group"><div class="setting"><span class="rule-app"><img v-if="icons[n]" :src="icons[n]" class="app-icon" alt=""/><AppWindow v-else :size="18"/><span class="rule-name"><strong>{{friendly[n]??n}}</strong><small v-if="friendly[n]">{{n}}</small></span></span><div class="row-actions"><span class="pill">{{v?'英文':'中文'}}</span><button class="icon-button" title="输入兼容性" :aria-expanded="compatName===n" :class="{selected:compatName===n}" :disabled="!isNative||busy" @click="showCompatibility(n)"><AppWindow :size="16"/></button><button class="icon-button" title="编辑" :aria-expanded="editing&&original===n" :class="{selected:editing&&original===n}" :disabled="!isNative||busy" @click="edit(n,v)"><Pencil :size="16"/></button><button class="icon-button" title="删除规则" :disabled="!isNative||busy" @click="closeCompatibility();remove=remove===n?'':n;editing=false;revealRule(n)"><Trash2 :size="16"/></button></div></div>
<Transition name="fade"><div v-if="compatName===n" :id="'rule-editor-'+n" class="rule-editor">
  <div class="editor-heading"><strong>输入兼容性</strong><button class="icon-button" title="关闭" aria-label="关闭输入兼容性" :disabled="busy" @click="closeCompatibility"><X :size="18"/></button></div>
  <small v-if="compatLoading">正在读取应用配置…</small><small v-else-if="!compatReady">未读取到配置，请关闭后重新打开。</small>
  <template v-else>
    <div class="editor-field"><div><strong>预编辑模式</strong><small>保存后请点击右上角应用，再彻底退出并重开对应程序；微信可能使用 wechat.exe 或 weixin.exe。</small></div><CreeSelect :model-value="compatibility" :options="preeditOptions" label="预编辑模式" :disabled="busy" @update:model-value="compatibility=String($event)"/></div>
    <div class="editor-field"><strong>英文补全</strong><CreeSelect :model-value="appCompletion" :options="completionOptions" label="英文补全" :disabled="busy" @update:model-value="appCompletion=String($event)"/></div>
    <div class="editor-field"><strong>候选主题</strong><CreeSelect :model-value="appTheme" :options="themeOptions" label="候选主题" :disabled="busy" @update:model-value="appTheme=String($event)"/></div>
    <div class="row-actions editor-actions"><button :disabled="busy" @click="closeCompatibility">取消</button><button class="primary" :disabled="busy||!compatReady" @click="saveCompatibility"><Check :size="16"/>保存</button></div>
  </template>
</div></Transition>
<Transition name="fade"><div v-if="editing&&original===n" :id="'rule-editor-'+n" class="rule-editor">
  <div class="editor-heading"><strong>编辑规则</strong><button class="icon-button" title="关闭" :disabled="busy" @click="editing=false"><X :size="18"/></button></div>
  <div class="editor-field"><strong>应用程序</strong><div class="row-actions"><small>{{name}}</small><button class="icon-button" title="定位应用 EXE 并更新图标" :disabled="busy" @click="pick"><FolderOpen :size="18"/></button></div></div>
  <div class="editor-field"><strong>初始输入状态</strong><div class="segment"><button :class="{selected:!english}" @click="english=false">中文</button><button :class="{selected:english}" @click="english=true">英文</button></div></div>
  <div class="row-actions editor-actions"><button :disabled="busy" @click="editing=false">取消</button><button class="primary" :disabled="busy" @click="save"><Check :size="16"/>保存</button></div>
</div></Transition>
<Transition name="fade"><div v-if="remove===n" :id="'rule-editor-'+n" class="rule-editor"><div class="editor-field"><strong>删除 {{n}} 的初始状态规则？</strong><div class="row-actions"><button class="primary" :disabled="busy" @click="del">删除</button><button :disabled="busy" @click="remove=''">取消</button></div></div></div></Transition>
</div><p v-if="!filtered.length" class="empty">没有匹配规则</p></div></section></template>
<style scoped>
.rule-group:not(:last-child){border-bottom:1px solid var(--line)}
.rule-group>.setting{border:0}
.rule-editor{display:grid;gap:12px;padding:14px 16px;margin:0 0 12px;background:var(--bg);border:1px solid var(--line);border-radius:20px;scroll-margin:12px}
.editor-heading,.editor-field{display:flex;justify-content:space-between;align-items:center;gap:12px;min-width:0}
.editor-heading strong{color:var(--accent);font-weight:650}
.editor-field>div:first-child{display:grid;gap:4px;min-width:0}
.editor-field strong{font-size:13px;font-weight:550}
.editor-actions{justify-content:flex-end}
.editor-actions>button:not(.primary){padding:9px 13px}
@media(max-width:540px){.editor-field{flex-wrap:wrap}.rule-editor{padding:12px}}
</style>