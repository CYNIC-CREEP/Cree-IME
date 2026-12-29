<script setup lang="ts">
import {computed,ref,onMounted,onBeforeUnmount,watch,shallowRef,nextTick} from 'vue'
import {Copy,Search,X,Plus,Pencil,ChevronDown,Trash2,Info} from 'lucide-vue-next'
import {catalog,livePhrases,refreshPhrases,notice,error,isNative,busy,act,type Phrase} from '../services/native'
import {invoke} from '@tauri-apps/api/core'
import {guideEntries,emojiEntries} from '../services/guide'
import {guideGroup,guideCodes,compactValue,formulaTips} from '../services/guide-format'
import {useUpgradeDraft} from '../services/upgradeGuard'
type GuideRow=Phrase & {readonly?:boolean,tip?:string,personal?:boolean}
const codeField=ref<HTMLInputElement>(),advanced=ref(false),scope=ref('全部')
const expanded=ref('')
const query=ref(''),group=ref('全部'),limit=ref(20)
const rows=computed<GuideRow[]>(()=>{
 const seen=new Set<string>()
 const unique=(p:GuideRow)=>{const k=p.code+'\u0000'+p.rime_text;if(seen.has(k))return false;seen.add(k);return true}
 const builtIn=new Set(catalog.map(p=>p.code+'\u0000'+p.rime_text))
 const templates=livePhrases.value.map(p=>{
  const formula=Object.hasOwn(formulaTips,p.code)&&catalog.some(c=>c.code===p.code&&c.rime_text===p.rime_text)
  const tip=formula?formulaTips[p.code]+'。仅支持的 TSF 宿主生效。':undefined
  return {...p,group:guideGroup(p.group),tip,personal:!builtIn.has(p.code+'\u0000'+p.rime_text)}
 })
 const reference=[...guideEntries,...emojiEntries].flatMap(g=>guideCodes(g.code).map(code=>({group:guideGroup(g.group),code,value:g.title,rime_text:g.title,weight:0,status:'内置指南',readonly:true,tip:g.tip})))
 return [...templates,...reference].filter(unique)
})
const scoped=computed(()=>scope.value==='我的短语'?rows.value.filter(p=>p.personal):rows.value)
const groups=computed(()=>[...new Set(scoped.value.map(p=>p.group))])
const filters=ref<HTMLElement>()
const showMore=ref(false)
const groupSlots=ref(4)
let sizeObserver:ResizeObserver|undefined
onMounted(()=>{
 if(!filters.value)return
 sizeObserver=new ResizeObserver(([entry])=>{
  // Reserve 190px for scope and disclosure. Each label takes at most 90px plus a 4px gap.
  groupSlots.value=Math.max(1,Math.floor((entry.contentRect.width-190)/94))
 })
 sizeObserver.observe(filters.value)
})
onBeforeUnmount(()=>sizeObserver?.disconnect())
const hasMore=computed(()=>groups.value.length>groupSlots.value)
const visibleGroups=computed(()=>{
 if(showMore.value||!hasMore.value)return groups.value
 const first=groups.value.slice(0,groupSlots.value)
 // If the user folds the extra categories, keep the active filter visible.
 if(group.value!=='全部'&&!first.includes(group.value))first[first.length-1]=group.value
 return first
})
watch(groups,list=>{
 if(group.value!=='全部'&&!list.includes(group.value))group.value='全部'
})
function changeScope(filter:string){
 scope.value=filter
 group.value='全部'
 showMore.value=false
}
const filtered=computed(()=>scoped.value.filter(p=>(group.value==='全部'||p.group===group.value)&&[p.code,p.value,p.rime_text,p.group,p.tip??''].some(v=>v.toLowerCase().includes(query.value.trim().toLowerCase()))))

const editing=ref(false),oldCode=ref(''),oldText=ref(''),code=ref(''),value=ref(''),weight=ref(100),editGroup=ref('自定义'),remove=shallowRef<Phrase|null>(null)
useUpgradeDraft('phrases',()=>editing.value,()=>({
 oldCode:oldCode.value,oldText:oldText.value,code:code.value,value:value.value,
 weight:weight.value,group:editGroup.value,advanced:advanced.value
}),data=>{
 edit()
 oldCode.value=data.oldCode;oldText.value=data.oldText
 code.value=data.code;value.value=data.value
 weight.value=data.weight;editGroup.value=data.group;advanced.value=data.advanced
})
watch([query,group,scope],()=>{limit.value=20;expanded.value='';remove.value=null})
function toggle(p:GuideRow){
 const key=p.code+'|'+p.rime_text
 expanded.value=expanded.value===key?'':key
}
onMounted(refreshPhrases)
const sameCode=computed(()=>livePhrases.value.filter(p=>p.code===code.value&&!(p.code===oldCode.value&&p.rime_text===oldText.value)).length)
function edit(p?:Phrase){oldCode.value=p?.code??'';oldText.value=p?.rime_text??'';code.value=oldCode.value;value.value=oldText.value;weight.value=p?.weight??100;editGroup.value=p?.group??(group.value==='全部'?'自定义':group.value);remove.value=null;advanced.value=false;editing.value=true
 void nextTick(()=>{codeField.value?.scrollIntoView({block:'center'});codeField.value?.focus()})
}
async function save(){if(await act('save_phrase',{oldCode:oldCode.value,oldText:oldText.value,code:code.value,value:value.value.replace(/\r\n?|\n/g,'\\n').replace(/\t/g,'\\t'),weight:weight.value,group:guideGroup(editGroup.value)},'已保存，请应用部署')){editing.value=false;await refreshPhrases()
 scope.value='全部';group.value='全部';query.value=code.value
}}
async function del(){if(!remove.value)return;if(await act('remove_phrase',{code:remove.value.code,value:remove.value.rime_text},'已删除，请应用部署')){remove.value=null;await refreshPhrases()}}
async function copy(v:string){try{if(isNative)await invoke('copy_phrase',{value:v});else await navigator.clipboard.writeText(v);notice.value='已复制'}catch(e){error.value=String(e)}}
</script>
<template>
 <section class="quick-phrases" aria-label="短语">
  <div class="guide-search-row">
   <div class="search"><Search :size="18"/>
    <input v-model="query" placeholder="搜索编码或内容" aria-label="搜索短语" @input="limit=20"/>
    <button v-if="query" aria-label="清空搜索" @click="query=''"><X :size="16"/></button>
   </div>
   <button class="icon-button" :disabled="busy||editing" title="添加快捷短语" aria-label="添加快捷短语" @click="edit()"><Plus/></button>
  </div>
  <div v-if="editing" class="panel phrase-edit">
   <div class="phrase-heading"><strong>{{oldCode?'编辑短语':'添加短语'}}</strong>
    <button aria-label="取消编辑" class="icon-button" :disabled="busy" @click="editing=false"><X :size="18"/></button>
   </div>
   <label>编码<input ref="codeField" v-model="code" maxlength="80" autocomplete="off" placeholder="例如 wdle" :disabled="busy"/></label>
   <label>内容<textarea v-model="value" rows="3" spellcheck="false" placeholder="例如 我到了，稍等一下" :disabled="busy"/></label>
   <span v-if="sameCode" class="phrase-warning">此编码还有 {{sameCode}} 条短语，可在更多选项中调整顺序。</span>
   <div v-if="advanced" class="phrase-options">
    <label>分类<input v-model="editGroup" list="phrase-groups" placeholder="自定义"/></label>
    <datalist id="phrase-groups"><option v-for="g in groups" :key="g" :value="g"/></datalist>
    <label>权重<input v-model.number="weight" type="number" min="0" max="100000" title="同一编码下，数值越大越靠前"/></label>
   </div>
   <div class="phrase-footer">
    <button class="phrase-advanced" :aria-expanded="advanced" @click="advanced=!advanced">更多选项<ChevronDown :size="16" :class="{rotated:advanced}"/></button>
    <button class="primary" :disabled="busy||!isNative||!code.trim()||!value.trim()||!editGroup.trim()" @click="save">保存</button>
   </div>
  </div>
  <div ref="filters" class="phrase-filters segment" role="group" aria-label="短语筛选">
   <button type="button" :class="{selected:scope==='全部'&&group==='全部'}" :aria-pressed="scope==='全部'&&group==='全部'" @click="changeScope('全部')">全部</button>
   <button type="button" :class="{selected:scope==='我的短语'}" :aria-pressed="scope==='我的短语'" @click="changeScope('我的短语')">我的短语</button>
   <button v-for="g in visibleGroups" :key="g" type="button" class="category" :title="g"
     :class="{selected:group===g}" :aria-pressed="group===g" @click="group=group===g?'全部':g">
    <span>{{g}}</span>
   </button>
   <button v-if="hasMore" type="button" :aria-expanded="showMore" :aria-label="showMore?'收起分类':'更多分类'"
     @click="showMore=!showMore">
    {{showMore?'收起':'更多'}}<ChevronDown :size="15" :class="{rotated:showMore}" aria-hidden="true"/>
   </button>
  </div>
  <div class="panel phrase-list">
   <template v-for="p in filtered.slice(0,limit)" :key="p.code+'|'+p.rime_text">
    <div v-if="remove===p" class="confirm-row">
     <span>删除 {{p.code}} 对应的短语？</span>
     <button class="primary" :disabled="busy" @click="del">删除</button>
     <button :disabled="busy" @click="remove=null">取消</button>
    </div>
    <div v-else class="vocab-row phrase-row">
     <button class="vocab-hit phrase-hit" :aria-expanded="expanded===p.code+'|'+p.rime_text" @click="toggle(p)">
      <code :title="p.code">{{p.code}}</code><span class="phrase-value" :title="p.value">{{compactValue(p.value)}}</span>
     </button>
     <div class="row-actions vocab-actions">
      <button v-if="!p.readonly" class="icon-button" title="编辑短语" :disabled="busy||editing" @click="edit(p)"><Pencil :size="15"/></button>
      <button v-if="!p.readonly" class="icon-button" title="删除短语" :disabled="!isNative||busy||editing" @click="remove=p"><Trash2 :size="15"/></button>
      <button v-if="p.readonly" class="icon-button" title="使用说明" @click="toggle(p)"><Info :size="15"/></button>
      <button class="icon-button" :title="p.readonly?'复制编码':'复制内容'" @click="copy(p.readonly?p.code:p.value)"><Copy :size="17"/></button>
     </div>
    </div>
    <div v-if="expanded===p.code+'|'+p.rime_text&&!remove" class="guide-detail">
      <small v-if="p.tip">{{p.tip}}</small><pre>{{p.value}}</pre>
    </div>
   </template>
   <p v-if="!filtered.length" class="empty">{{scope==='我的短语'&&!query&&group==='全部'?'点搜索框旁的加号添加短语':'没有匹配结果'}}</p>
   <button v-if="filtered.length>limit" class="more" @click="limit+=20">显示更多</button>
  </div>
 </section>
</template>
<style scoped>
.quick-phrases .phrase-edit{padding:14px 18px 16px;gap:12px}
.phrase-edit label{display:flex;flex-direction:column;gap:6px;font-size:13px;color:var(--muted);min-width:0}
.phrase-edit input,.phrase-edit textarea{font-size:14px;color:var(--ink);padding:10px 12px;border-radius:13px}
.phrase-footer,.phrase-heading{display:flex;align-items:center;justify-content:space-between;gap:12px}
.phrase-filters{margin:14px 0;flex-wrap:wrap;align-items:center}
.phrase-filters button{white-space:nowrap;min-width:0;gap:3px;padding:8px}
.phrase-filters .category{max-width:min(100%,90px)}
.phrase-filters .category span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.phrase-filters .category:focus-visible{outline-offset:-2px}
.phrase-options{display:grid;grid-template-columns:1fr minmax(94px,30%);gap:12px}
.phrase-advanced{display:inline-flex;gap:6px;align-items:center;color:var(--accent);padding:8px 0}
.rotated{transform:rotate(180deg)}
.phrase-warning{font-size:13px;color:var(--muted)}
.phrase-hit{display:grid;grid-template-columns:clamp(54px,14vw,158px) minmax(0,1fr)}
.phrase-hit code,.phrase-hit .phrase-value{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.quick-phrases .confirm-row{min-height:54px;padding:6px 0;border-bottom:1px solid var(--line)}
</style>
