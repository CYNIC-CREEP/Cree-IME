<script setup lang="ts">
import {computed,nextTick,onMounted,ref,watch,type Component} from 'vue'
import {
 ArrowLeft,AudioLines,BookOpen,BookPlus,Braces,ChevronRight,ContactRound,Database,Download,ExternalLink,
 FileText,FolderOpen,Grid3X3,Keyboard,Languages,ListOrdered,Map,MapPin,MicVocal,Pause,Play,Search,Sigma,
 SpellCheck,Upload,UserRound,WholeWord,X
} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import {act,isNative,busy,error,notice} from '../services/native'
import {progress,modelBusy,modelPercent,modelSpeed,refreshTransfer,transfer,cancelTransfer,pauseTransfer} from '../services/model'
import {storeToRefs} from 'pinia'
import {useUI} from '../stores/ui'
import {nameDraft} from '../services/nameDraft'
import Phrases from './Phrases.vue'
import NamesList from '../components/NamesList.vue'
import ReportDialog from '../components/ReportDialog.vue'
import PersonalWords from '../components/PersonalWords.vue'
import CreeSwitch from '../components/CreeSwitch.vue'
import HelpTip from '../components/HelpTip.vue'
type Inventory={base:string,files:string[],curated:number,added:number,skipped:number,learning:boolean,contextual:boolean,personal:number}
type Model={present:boolean,bytes:number,expected_bytes:number,sha256:string}
const inv=ref<Inventory|null>(null),model=ref<Model|null>(null)
const downloadConfirm=ref(false),inventoryError=ref('')
const {lexiconTab:tab}=storeToRefs(useUI())
const tabs=[
 {key:'overview',title:'概览'},
 {key:'personal',title:'个人词库'},
 {key:'names',title:'姓名库'},
 {key:'phrases',title:'短语'}
] as const
async function load(){
 if(!isNative)return
 inventoryError.value=''
 const [files,grammar]=await Promise.allSettled([invoke<Inventory>('inventory'),invoke<Model>('model_info')])
 if(files.status==='fulfilled')inv.value=files.value
 else inventoryError.value=error.value=String(files.reason)
 if(grammar.status==='fulfilled')model.value=grammar.value
 else if(!inventoryError.value)error.value=String(grammar.reason)
}
onMounted(()=>{void load();void refreshTransfer()})
watch(nameDraft,v=>{if(v)tab.value='names'})
const inLibrary=computed(()=>tab.value==='library')
const libraryTrigger=ref<HTMLButtonElement>(),libraryBack=ref<HTMLButtonElement>()
const libraryQuery=ref(''),librarySearch=ref<HTMLInputElement>()
let overviewTop=0
function showLibrary(){
 overviewTop=document.querySelector('main')?.scrollTop??0
 libraryQuery.value=''
 tab.value='library'
}
function leaveLibrary(){
 tab.value='overview'
}
function libraryKey(event:KeyboardEvent){
 if(!inLibrary.value||event.key!=='Escape'||event.isComposing||event.keyCode===229||
    event.defaultPrevented||document.querySelector('dialog[open]'))return
 event.preventDefault()
 if(libraryQuery.value){
  libraryQuery.value=''
  librarySearch.value?.focus()
 }else leaveLibrary()
}
watch(tab,async(current,previous)=>{
 const back=previous==='library'&&current==='overview'
 await nextTick()
 if(tab.value!==current)return
 document.querySelector('main')?.scrollTo({top:back?overviewTop:0})
 if(back)libraryTrigger.value?.focus({preventScroll:true})
 if(current==='library')libraryBack.value?.focus({preventScroll:true})
})
watch(()=>progress.value.phase,(v)=>{if(v==='complete')void load()})
type DictionaryPreview={file:string,bytes:number,personal:boolean,header:string,rows:string[][],limited:boolean,row_count:number|null}
const preview=ref<DictionaryPreview|null>(null),previewError=ref(''),previewLoading=ref(false),dialog=ref<HTMLDialogElement|null>(null),headerOpen=ref(false),previewName=ref('')
const names:Record<string,string>={'cree_places.dict.yaml':'地点和商户','cree_personal.dict.yaml':'个人词库','cree_imported.dict.yaml':'已启用分组','cree_priority.dict.yaml':'中文候选排序补丁','cree_english_core.dict.yaml':'英文高频词库','cree_english_extension.dict.yaml':'英文补充词库','cree_professional.dict.yaml':'数学、编程与 AI','custom_phrase.dict.yaml':'快捷短语','dicts/abbrev.dict.yaml':'简码词库','dicts/cuoyin.dict.yaml':'常见错音','dicts/diming.dict.yaml':'地名词库','dicts/duoyin.dict.yaml':'多音字','dicts/en.dict.yaml':'万象英文原始词库','dicts/jichu.dict.yaml':'基础词库','dicts/mingren.dict.yaml':'名人词库','dicts/mixed.dict.yaml':'中英混输','dicts/t9_abbrev.dict.yaml':'九键简码','dicts/yiren.dict.yaml':'艺人词库','dicts/zi.dict.yaml':'单字词库','wanxiang.dict.yaml':'万象主词库索引','wanxiang_english.dict.yaml':'英文方案词库','wanxiang_mixedcode.dict.yaml':'混合编码','wanxiang_reverse.dict.yaml':'反查词库','wanxiang_abbrev.dict.yaml':'全拼简码','wanxiang_abbrev_t9.dict.yaml':'九键方案简码'}
function friendly(file:string){return names[file]??file}
const fileIcons:Record<string,Component>={
 'cree_places.dict.yaml':MapPin,
 'cree_personal.dict.yaml':UserRound,
 'cree_imported.dict.yaml':FolderOpen,
 'cree_priority.dict.yaml':ListOrdered,
 'cree_english_core.dict.yaml':Languages,
 'cree_english_extension.dict.yaml':BookPlus,
 'cree_professional.dict.yaml':Sigma,
 'custom_phrase.dict.yaml':Braces,
 'dicts/abbrev.dict.yaml':Keyboard,
 'dicts/cuoyin.dict.yaml':SpellCheck,
 'dicts/diming.dict.yaml':Map,
 'dicts/duoyin.dict.yaml':AudioLines,
 'dicts/en.dict.yaml':Languages,
 'dicts/jichu.dict.yaml':BookOpen,
 'dicts/mingren.dict.yaml':ContactRound,
 'dicts/mixed.dict.yaml':Languages,
 'dicts/t9_abbrev.dict.yaml':Grid3X3,
 'dicts/yiren.dict.yaml':MicVocal,
 'dicts/zi.dict.yaml':WholeWord,
 'wanxiang.dict.yaml':Database,
 'wanxiang_english.dict.yaml':BookOpen,
 'wanxiang_mixedcode.dict.yaml':Languages,
 'wanxiang_reverse.dict.yaml':Search,
 'wanxiang_abbrev.dict.yaml':Keyboard,
 'wanxiang_abbrev_t9.dict.yaml':Grid3X3
}
const matchingFiles=computed(()=>{
 const q=libraryQuery.value.trim().toLowerCase()
 return (inv.value?.files??[]).filter(file=>!q||file.toLowerCase().includes(q)||friendly(file).toLowerCase().includes(q))
})
const mb=(n:number)=>(n/1000000).toFixed(1)+' MB'
const transferLabel=computed(()=>progress.value.cancel_requested&&modelBusy.value?'正在取消…':progress.value.pause_requested&&modelBusy.value?'正在暂停…':({downloading:'正在下载',paused:'已暂停',verifying:'正在校验 SHA256',installing:'正在安装',importing:'正在导入',cancelled:'已取消',failed:'任务失败',complete:'已校验',idle:'等待启动'} as Record<string,string>)[progress.value.phase]??'')
const modelLabel=computed(()=>{
 const file=model.value
 if(modelBusy.value||(!file?.present&&progress.value.phase==='paused'))return transferLabel.value
 if(!file?.present)return '未安装'
 return file.bytes===file.expected_bytes?'已下载':'文件大小异常'
})
const searchQuery=ref(''),searchOffset=ref(0),searchPage=ref<{rows:string[][],total:number}|null>(null)
type ConflictReport={duplicate_keys:number,weight_conflicts:number,examples:string[]}
const conflictDialog=ref<HTMLDialogElement|null>(null)
const conflicts=ref<ConflictReport|null>(null)
const checking=ref(false),checkError=ref('')
async function searchDictionary(offset=0){const epoch=++previewEpoch;searchOffset.value=Math.max(0,offset);previewLoading.value=true;previewError.value='';try{const p=await invoke<{rows:string[][],total:number}>('search_dictionary',{name:previewName.value,query:searchQuery.value.trim(),offset:searchOffset.value});if(epoch===previewEpoch)searchPage.value=p}catch(e){if(epoch===previewEpoch)previewError.value=String(e)}finally{if(epoch===previewEpoch)previewLoading.value=false}}
async function checkConflicts(){
 const box=conflictDialog.value
 if(!isNative||busy.value||!box)return
 if(!box.open)box.showModal()
 // Closing and reopening while the native check runs should reuse the same request.
 if(checking.value)return
 checking.value=true
 checkError.value=''
 conflicts.value=null
 try{conflicts.value=await invoke<ConflictReport>('dictionary_conflicts')}
 catch(e){checkError.value=String(e)}
 finally{checking.value=false}
}
const reportBusy=ref(false)
const report=ref<InstanceType<typeof ReportDialog>|null>(null)
async function makeReport(){
 if(!isNative||reportBusy.value)return
 reportBusy.value=true
 try{
  const result=await invoke<{path:string,summary:string}>('usage_report')
  if(report.value)report.value.show(result.path,result.summary)
  else notice.value='使用习惯报告已保存到 '+result.path
 }catch(e){error.value=String(e)}
 finally{reportBusy.value=false}
}
const resetConfirm=ref(false)
async function resetLearned(){if(await act('reset_learning',{},'学习词频已重置，原数据库保留在用户目录备份中')){resetConfirm.value=false;await load()}}
async function backupVocab(){try{if(await invoke<boolean>('backup_vocab'))notice.value='词库备份已完成'}catch(e){error.value=String(e)}}
let previewEpoch=0
async function showPreview(file:string){const epoch=++previewEpoch;previewName.value=file;searchQuery.value='';searchOffset.value=0;searchPage.value=null;preview.value=null;previewError.value='';headerOpen.value=false;previewLoading.value=true;dialog.value?.showModal();try{const data=await invoke<DictionaryPreview>('preview_dictionary',{name:file});if(epoch===previewEpoch)preview.value=data}catch(e){if(epoch===previewEpoch)previewError.value=String(e)}finally{if(epoch===previewEpoch)previewLoading.value=false}}
function closePreview(){++previewEpoch;dialog.value?.close()}
async function openOriginal(){try{await invoke('open_dictionary',{name:previewName.value})}catch(e){previewError.value=String(e)}}
async function modelAction(cmd:'download_model'|'import_model'){downloadConfirm.value=false;if(await transfer(cmd))await load()}
async function toggle(cmd:string,value:boolean){if(await act(cmd,{value},'已保存，请应用部署'))await load()}
</script>
<template>
<section class="page" @keydown="libraryKey">
 <div class="page-heading" :class="{'library-heading':inLibrary}">
  <button v-if="inLibrary" ref="libraryBack" class="icon-button back" type="button" aria-label="返回词库" title="返回词库" @click="leaveLibrary">
   <ArrowLeft :size="18" aria-hidden="true"/>
  </button>
  <h1>{{inLibrary?'万象 Base':'词库'}}</h1>
 </div>
 <template v-if="inLibrary">
  <div class="search library-search" role="search">
   <Search :size="17" aria-hidden="true"/>
   <input ref="librarySearch" v-model="libraryQuery" autocomplete="off" spellcheck="false" aria-label="搜索词库名称或文件名" placeholder="搜索词库名称或文件名"/>
   <button v-if="libraryQuery" type="button" aria-label="清空搜索" title="清空搜索" @click="libraryQuery='';librarySearch?.focus()"><X :size="16"/></button>
  </div>
  <div class="panel library-files">
   <button v-for="file in matchingFiles" :key="file" type="button" class="setting section-toggle library-link"
     :disabled="!isNative" aria-haspopup="dialog" @click="showPreview(file)">
    <component :is="fileIcons[file]??FileText" :size="18" aria-hidden="true"/>
    <span class="file-label">{{friendly(file)}}<small>{{file}}</small></span>
    <ChevronRight :size="16" aria-hidden="true"/>
   </button>
   <div v-if="!matchingFiles.length" class="empty" role="status">
    <template v-if="!inv&&isNative">{{inventoryError?'无法加载词库':'正在读取…'}} <button v-if="inventoryError" @click="load">重试</button></template>
    <template v-else>{{libraryQuery.trim()?'未找到匹配的词库':'暂无词库文件'}}</template>
   </div>
  </div>
 </template>
 <div v-else class="segment page-tabs" role="group" aria-label="词库分类">
  <button v-for="item in tabs" :key="item.key" :class="{selected:tab===item.key}" :aria-pressed="tab===item.key" @click="tab=item.key">{{item.title}}</button>
 </div>
<ReportDialog ref="report" habits/>
<template v-if="tab==='overview'"><h2 class="section-label">本地学习</h2>
<div class="panel">
 <div class="setting">
  <span class="field-label">输入学习<HelpTip text="根据实际选词调整本地词频。关闭并应用后暂停中文学习与使用统计，已有记录会保留。选中候选后按 Shift + Delete 可以单独移除该词的学习记录。"/></span>
  <CreeSwitch label="输入学习" :model-value="inv?.learning??true" :disabled="!isNative||busy||!inv" @update:model-value="toggle('set_learning',$event)"/>
 </div>
 <div class="setting">
  <span class="field-label">使用习惯报告<HelpTip text="汇总本次服务运行期间的候选采用率。仅在本机生成，保留最近一份。不含文字、拼音和应用名。"/></span>
  <button class="primary" :disabled="!isNative||busy||reportBusy" @click="makeReport">{{reportBusy?'生成中…':'生成'}}</button>
 </div>
 <div class="setting"><span class="field-label">重置学习记录<HelpTip text="重置中英文学习词频和本次统计。原数据库会保留在本地备份。个人词库、姓名、短语与已导出报告均保留。"/></span><button class="primary" :disabled="!isNative||busy" @click="resetConfirm=true">重置</button></div><div v-if="resetConfirm" class="confirm-row"><span>重置中英文学习记录？原数据库将保留在本地备份。</span><button class="primary" :disabled="busy" @click="resetLearned">确认重置</button><button :disabled="busy" @click="resetConfirm=false">取消</button></div></div>
<h2 class="section-label">内置词库</h2>
<div class="panel">
 <button ref="libraryTrigger" type="button" class="setting section-toggle library-link" @click="showLibrary">
  <Database :size="18" aria-hidden="true"/>
  <span class="file-label">万象 Base</span>
  <span class="version">{{inv?.base??'18.2.1'}}</span>
  <ChevronRight :size="16" aria-hidden="true"/>
 </button>
</div>
<h2 class="section-label">词库维护</h2>
<div class="panel">
 <div class="setting">
  <span class="field-label">词条冲突<HelpTip text="检查重复词条和权重差异，不会自动删除词条。"/></span>
  <button class="primary maintenance-action" aria-haspopup="dialog" :disabled="!isNative||busy" @click="checkConflicts">检查</button>
 </div>
 <div class="setting"><span class="field-label">词库备份<HelpTip text="备份个人词条、姓名和所有词库分组。不含模型或其他设置。"/></span><button class="primary maintenance-action" :disabled="!isNative||busy" @click="backupVocab">备份</button></div></div>
<dialog ref="conflictDialog" class="dict-dialog summary-dialog conflict-dialog" aria-labelledby="conflict-title">
 <header class="dialog-heading">
  <h2 id="conflict-title">词条冲突</h2>
  <button class="icon-button" aria-label="关闭" @click="conflictDialog?.close()"><X :size="18"/></button>
 </header>
 <p v-if="checking" role="status">正在检查词条…</p>
 <template v-else-if="checkError">
  <p role="alert">{{checkError}}</p>
  <footer class="dialog-actions">
   <button @click="conflictDialog?.close()">取消</button>
   <button class="primary" :disabled="busy" @click="checkConflicts">重试</button>
  </footer>
 </template>
 <template v-else-if="conflicts">
  <p v-if="!conflicts.duplicate_keys" role="status">未发现重复词条或权重冲突</p>
  <template v-else>
   <p role="status">重复词条 {{conflicts.duplicate_keys}} 组，权重冲突 {{conflicts.weight_conflicts}} 组</p>
   <ul v-if="conflicts.examples.length" aria-label="重复词条示例" class="conflict-list" tabindex="0">
    <li v-for="(example,i) in conflicts.examples" :key="i">{{example}}</li>
   </ul>
   <small v-if="conflicts.duplicate_keys>conflicts.examples.length">仅展示前 {{conflicts.examples.length}} 组</small>
  </template>
 </template>
</dialog>
<h2 class="section-label">语法模型</h2><div class="panel"><div class="setting"><span class="field-label">万象 LTS<HelpTip text="本地语法模型，辅助整句拼音切分与候选排序。下载后部署，不能保证每句都更准确。"/></span><span class="pill">{{modelLabel}}</span></div><div v-if="!model?.present&&!modelBusy&&progress.phase!=='paused'" class="setting"><button class="primary" :disabled="!isNative||busy" @click="downloadConfirm=true"><Download :size="16"/>下载模型</button><div class="row-actions"><button class="icon-button" title="导入本地模型" :disabled="!isNative||busy" @click="modelAction('import_model')"><Upload :size="18"/></button><button class="icon-button" title="官方来源" :disabled="!isNative||busy" @click="act('open_model_source')"><ExternalLink :size="17"/></button></div></div><div v-if="modelBusy||(!model?.present&&progress.phase==='paused')" class="transfer-panel" role="status"><div class="transfer-meta"><span>{{transferLabel}}</span><strong v-if="['downloading','paused'].includes(progress.phase)">{{modelPercent.toFixed(1)}}%</strong></div><progress v-if="progress.phase!=='importing'" :value="progress.bytes" :max="progress.total" aria-label="模型下载进度"/><div class="transfer-meta"><small v-if="progress.phase!=='importing'">{{mb(progress.bytes)}} / {{mb(progress.total)}}</small><small v-if="progress.phase==='downloading'&&modelSpeed>0">{{mb(modelSpeed)}}/s</small><div class="transfer-controls"><button v-if="progress.phase==='paused'&&!modelBusy" class="icon-button" title="继续下载" aria-label="继续下载" @click="modelAction('download_model')"><Play :size="18"/></button><button v-if="progress.phase==='downloading'" class="icon-button" title="暂停下载" aria-label="暂停下载" :disabled="progress.pause_requested||progress.cancel_requested" @click="pauseTransfer"><Pause :size="18"/></button><button v-if="['downloading','verifying','paused'].includes(progress.phase)" class="icon-button" :disabled="progress.cancel_requested" aria-label="取消下载" title="取消下载" @click="cancelTransfer"><X :size="18"/></button></div></div></div><div v-if="downloadConfirm&&!modelBusy" class="confirm-row"><span>从官方来源下载语法模型（约 380 MB）？</span><button class="primary" :disabled="busy" @click="modelAction('download_model')">下载</button><button @click="downloadConfirm=false">取消</button></div><div class="setting"><span class="field-label">模型上下文预测<HelpTip text="使用已校验的 LTS 模型进行上下文预测，不改变个人学习词频或万象独立的上下文调频开关。"/></span><CreeSwitch label="模型上下文预测" :model-value="inv?.contextual??false" :disabled="!isNative||busy||modelBusy||!model?.present" @update:model-value="toggle('set_contextual',$event)"/></div></div></template>
<KeepAlive>
 <PersonalWords v-if="tab==='personal'"/>
 <NamesList v-else-if="tab==='names'"/>
 <Phrases v-else-if="tab==='phrases'"/>
</KeepAlive>
<dialog ref="dialog" class="dict-dialog" @close="previewEpoch++" @click.self="closePreview"><div class="dialog-heading"><div><h2>{{friendly(previewName)}}</h2><small>{{previewName}}</small><small v-if="previewName==='cree_priority.dict.yaml'">排序校正数据，不重复导入基础词库。</small><small v-else-if="previewName==='wanxiang_english.dict.yaml'||previewName==='wanxiang.dict.yaml'">索引文件，实际词条位于引用的词库。</small></div><button class="icon-button" title="关闭" aria-label="关闭预览" @click="closePreview"><X/></button></div><div v-if="previewLoading" class="empty">正在读取…</div><div v-else-if="previewError" class="empty danger">{{previewError}}</div><template v-if="preview"><div class="dialog-meta"><small>{{mb(preview.bytes)}}，{{preview.personal?'用户词库':'内置词库'}}，{{preview.row_count===null?'未统计':preview.row_count.toLocaleString()+' 条直接词条'}}</small><button class="icon-button" title="用记事本打开原文件" aria-label="打开原文件" @click="openOriginal"><ExternalLink :size="18"/></button></div><button class="more" @click="headerOpen=!headerOpen">{{headerOpen?'收起文件头':'查看文件头'}}</button><pre v-if="headerOpen" class="dict-header">{{preview.header}}</pre>
<form class="search dict-search" role="search" @submit.prevent="searchDictionary(0)">
 <button type="submit" title="搜索" aria-label="搜索"><Search :size="17" aria-hidden="true"/></button>
 <input v-model="searchQuery" maxlength="256" autocomplete="off" aria-label="检索整个词库" placeholder="搜索词语、拼音或权重"/>
</form><div v-if="searchPage" class="row-actions dict-pagination"><button :disabled="searchOffset===0||previewLoading" @click="searchDictionary(searchOffset-100)">上一页</button><small>{{searchPage.total?searchOffset+1:0}}–{{Math.min(searchOffset+100,searchPage.total)}} / {{searchPage.total}}</small><button :disabled="searchOffset+100>=searchPage.total||previewLoading" @click="searchDictionary(searchOffset+100)">下一页</button></div><div class="dict-sample"><div v-for="(row,i) in (searchPage?.rows??preview.rows)" :key="i" class="dict-row"><span v-for="(cell,j) in row" :key="j">{{cell}}</span></div><p v-if="!(searchPage?.rows??preview.rows).length" class="empty">该文件为索引、空词库，或采样范围内无词条。</p></div><small v-if="preview.limited&&!searchPage">默认显示前 100 条；使用搜索可检索全部直接词条。</small></template></dialog>
</section></template>
<style scoped>
.conflict-dialog p{margin:14px 0 2px;overflow-wrap:anywhere}
.conflict-list{margin-top:14px;padding:0;max-height:min(43vh,300px);overflow:auto;overscroll-behavior:contain;list-style:none;user-select:text;scrollbar-width:thin;scrollbar-color:var(--line) transparent}
.conflict-list li{padding:10px 0;border-top:1px solid var(--line);line-height:1.55;overflow-wrap:anywhere}
.conflict-list:focus-visible{outline:2px solid var(--accent);outline-offset:2px}

.library-heading{justify-content:flex-start;align-items:center;gap:12px}
.library-heading .back{width:38px;height:38px;border:1px solid var(--line);background:var(--paper);border-radius:50%;color:var(--ink)}
.library-heading .back:hover{background:var(--hover);color:var(--accent);transform:none}
.library-search{margin-bottom:18px;min-height:46px}
.library-search button,.dict-search button{display:grid;place-items:center}
.library-search input:focus,.dict-search input:focus{outline:none;box-shadow:none}
.dict-search button{padding:0;flex:none;color:var(--accent)}
.dict-search button:hover{transform:none}
button.setting.section-toggle.library-link{
 display:flex;align-items:center;flex-wrap:nowrap;gap:12px;
 width:calc(100% + 2 * var(--panel-gutter));margin-inline:calc(-1 * var(--panel-gutter));padding-inline:var(--panel-gutter)
}
button.setting.section-toggle.library-link::before{inset:var(--row-inset)}
button.setting.section-toggle.library-link:not(:last-child)::after{inset-inline:var(--panel-gutter)}
.library-link>svg:first-child{color:var(--accent)}
.library-link .file-label{display:grid;flex:1;min-width:0;gap:3px;overflow-wrap:anywhere}
.library-link .version{color:var(--muted);font-variant-numeric:tabular-nums}
.library-files .empty{min-height:160px;display:flex;align-items:center;justify-content:center;gap:8px}
.page-tabs{max-width:100%;flex-wrap:wrap}
.maintenance-action{min-width:64px;justify-content:center}
.transfer-controls{margin-left:auto;display:flex;align-items:center;gap:6px;flex-shrink:0}
</style>
