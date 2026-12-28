<script setup lang="ts">
import {computed,ref,onMounted,watch} from 'vue'
import {Search,Copy} from 'lucide-vue-next'
import {livePhrases,refreshPhrases,notice,error,isNative} from '../services/native'
import {invoke} from '@tauri-apps/api/core'
import {emojiEntries,guideEntries} from '../services/guide'
defineProps<{embedded?:boolean}>()
const q=ref(''),category=ref('全部'),limit=ref(20)
const entries=[
 {title:'公式自动光标定位',code:'ltinline · ltblock · ltinlineb · ltblockb · ltfracempty · ltsqrtempty',tip:'在支持的应用里，插入空公式后，光标会移到公式中间。',group:'公式环境'},
 ...guideEntries,
 {title:'间隔号 ·',code:'zzdot / jiangehao',tip:'中文模式下输入任意一个编码，再选间隔号。',group:'符号'},
 {title:'规则',code:'.exe',tip:'设置进程初始中文或英文，保存后应用部署。',group:'设置'},
 {title:'快捷短语与公式',code:'LaTeX / 公式环境',tip:'搜索输出内容或对应编码。修改后重新部署。',group:'设置'}
]
const splitCodes=(code:string)=>code==='zzdot / jiangehao'?['zzdot','jiangehao']:code==='- / ='?['-','=']:code.split(' · ')
const referenceGroups=new Set(['编程术语','代码短语','希腊字母','高等数学','集合与逻辑','数集','LaTeX','公式环境','符号'])
const all=computed(()=>[...entries,...emojiEntries,...livePhrases.value.filter(p=>referenceGroups.has(p.group)).map(p=>({title:p.value,code:p.code,tip:'输入编码后选择候选。',group:p.group}))])
const categories=computed(()=>['全部',...new Set(all.value.map(p=>p.group))])
const filtered=computed(()=>all.value.filter(p=>(category.value==='全部'||p.group===category.value)&&[p.title,p.code,p.tip,p.group].join(' ').toLowerCase().includes(q.value.trim().toLowerCase())))
watch([q,category],()=>limit.value=20)
async function copy(v:string){try{if(isNative)await invoke('copy_phrase',{value:v});else await navigator.clipboard.writeText(v);notice.value='已复制'}catch(e){error.value=String(e)}}
onMounted(refreshPhrases)
</script><template><section class="page"><h1 v-if="!embedded">使用教程</h1><div class="search"><Search :size="18"/><input v-model="q" placeholder="搜索间隔号、公式或编码"/></div><div class="chips"><button v-for="g in categories" :key="g" :class="{selected:category===g}" @click="category=g">{{g}}</button></div><div class="panel"><div v-for="(g,i) in filtered.slice(0,limit)" :key="i" class="guide-row"><strong class="guide-title">{{g.title}}</strong><div class="code-chips"><button v-for="c in splitCodes(g.code)" :key="c"  :disabled="g.group==='设置'" title="复制此编码" @click="copy(c)"><code>{{c}}</code><Copy :size="13"/></button></div><small>{{g.tip}}</small></div><p v-if="!filtered.length" class="empty">没有匹配结果</p><button v-if="filtered.length>limit" class="more" @click="limit+=20">显示更多</button></div><small>有些指令取决于输入方案和设置。修改短语请切换至短语管理。</small></section></template>
