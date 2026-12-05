<script setup lang="ts">
import {computed,ref,onMounted,watch} from 'vue'
import {Copy,Search,X,Plus,Pencil,Check,Trash2,HelpCircle,Info} from 'lucide-vue-next'
import {catalog,livePhrases,refreshPhrases,notice,error,isNative,busy,act,type Phrase} from '../services/native'
import {invoke} from '@tauri-apps/api/core'
import {guideEntries,emojiEntries} from '../services/guide'
import {guideGroup,guideCodes,compactValue,formulaTips} from '../services/guide-format'
type GuideRow=Phrase & {readonly?:boolean,tip?:string}
const expanded=ref('')
const query=ref(''),group=ref('全部'),limit=ref(20)
const rows=computed<GuideRow[]>(()=>{
 const seen=new Set<string>()
 const unique=(p:GuideRow)=>{const k=p.code+'\u0000'+p.rime_text;if(seen.has(k))return false;seen.add(k);return true}
 const templates=livePhrases.value.map(p=>{
  const formula=Object.hasOwn(formulaTips,p.code)&&catalog.some(c=>c.code===p.code&&c.rime_text===p.rime_text)
  const tip=formula?formulaTips[p.code]+' · 仅支持的 TSF 宿主生效。':undefined
  return {...p,group:guideGroup(p.group),tip}
 })
 const reference=[...guideEntries,...emojiEntries].flatMap(g=>guideCodes(g.code).map(code=>({group:guideGroup(g.group),code,value:g.title,rime_text:g.title,weight:0,status:'内置指南',readonly:true,tip:g.tip})))
 return [...templates,...reference].filter(unique)
})
const groups=computed(()=>['全部',...new Set(rows.value.map(p=>p.group))])
const filtered=computed(()=>rows.value.filter(p=>(group.value==='全部'||p.group===group.value)&&[p.code,p.value,p.rime_text,p.group,p.tip??''].some(v=>v.toLowerCase().includes(query.value.trim().toLowerCase()))))
watch([query,group],()=>{limit.value=20;expanded.value=''})
const editing=ref(false),oldCode=ref(''),oldText=ref(''),code=ref(''),value=ref(''),weight=ref(100),editGroup=ref('自定义'),remove=ref<Phrase|null>(null)
onMounted(refreshPhrases)
const sameCode=computed(()=>livePhrases.value.filter(p=>p.code===code.value&&!(p.code===oldCode.value&&p.rime_text===oldText.value)).length)
function edit(p?:Phrase){oldCode.value=p?.code??'';oldText.value=p?.rime_text??'';code.value=oldCode.value;value.value=oldText.value;weight.value=p?.weight??100;editGroup.value=p?.group??(group.value==='全部'?'自定义':group.value);remove.value=null;editing.value=true}
async function save(){if(await act('save_phrase',{oldCode:oldCode.value,oldText:oldText.value,code:code.value,value:value.value,weight:weight.value,group:guideGroup(editGroup.value)},'已保存，请应用部署')){editing.value=false;await refreshPhrases()}}
async function del(){if(!remove.value)return;if(await act('remove_phrase',{code:remove.value.code,value:remove.value.rime_text},'已删除，请应用部署')){remove.value=null;await refreshPhrases()}}
async function copy(v:string){try{if(isNative)await invoke('copy_phrase',{value:v});else await navigator.clipboard.writeText(v);notice.value='已复制'}catch(e){error.value=String(e)}}
</script><template><section class="page"><div class="page-heading"><h1>指南</h1></div><div class="guide-search-row"><div class="search"><Search :size="18"/><input v-model="query" placeholder="搜索编码或内容" @input="limit=20"/><button v-if="query" title="清空搜索" @click="query=''"><X :size="16"/></button></div><button class="icon-button" :disabled="!isNative||busy" title="添加词条" @click="edit()"><Plus/></button></div><div class="chips"><button v-for="g in groups" :key="g" :class="{selected:group===g}" @click="group=g;limit=20">{{g}}</button></div><div v-if="editing" class="panel phrase-edit"><input v-model="code" placeholder="编码"/><textarea v-model="value" rows="3" placeholder="Rime 原始输出（保留转义）"/><input v-model="editGroup" list="phrase-groups" placeholder="分类（可输入新分类）"/><datalist id="phrase-groups"><option v-for="g in groups.filter(x=>x!=='全部')" :key="g" :value="g"/></datalist><small v-if="sameCode">已有 {{sameCode}} 条相同编码，可通过权重调整排序。</small><div class="row-actions"><small>权重</small><span tabindex="0" title="影响相同编码词条的排序；通常保持 100 即可，并非百分比。"><HelpCircle :size="15"/></span><input v-model.number="weight" type="number" min="0" max="100000"/><button class="icon-button" title="保存" :disabled="busy||!code||!value||!editGroup" @click="save"><Check/></button><button class="icon-button" title="取消" @click="editing=false"><X/></button></div></div><div v-if="remove" class="panel confirm-row"><span>删除 {{remove.code}} 对应的词条？</span><button class="primary" :disabled="busy" @click="del">删除</button><button @click="remove=null">取消</button></div><div class="panel phrase-list"><template v-for="p in filtered.slice(0,limit)" :key="p.code+'|'+p.rime_text"><div class="phrase-row"><code :title="p.code">{{p.code}}</code><span class="phrase-value" :title="p.value">{{compactValue(p.value)}}</span><div class="row-actions"><button v-if="!p.readonly" class="icon-button" title="编辑词条" :disabled="!isNative||busy" @click="edit(p)"><Pencil :size="15"/></button><button v-if="!p.readonly" class="icon-button" title="删除词条" :disabled="!isNative||busy" @click="remove=p;editing=false"><Trash2 :size="15"/></button><button v-if="p.readonly||p.tip||p.value.includes('\n')||p.value.length>80" class="icon-button" title="使用说明或完整内容" @click="expanded=expanded===p.code+'|'+p.rime_text?'':p.code+'|'+p.rime_text"><Info :size="15"/></button><button class="icon-button" :title="p.readonly?'复制编码':'复制内容'" @click="copy(p.readonly?p.code:p.value)"><Copy :size="17"/></button></div></div><div v-if="expanded===p.code+'|'+p.rime_text" class="guide-detail"><small v-if="p.tip">{{p.tip}}</small><pre v-if="!p.readonly&&(p.value.includes('\n')||p.value.length>80)">{{p.value}}</pre></div></template><p v-if="!filtered.length" class="empty">没有匹配结果</p><button v-if="filtered.length>limit" class="more" @click="limit+=20">显示更多</button></div></section></template>