<script setup lang="ts">
import {computed,ref,onMounted,watch} from 'vue'
import {Search,Copy} from 'lucide-vue-next'
import {livePhrases,refreshPhrases,notice,error,isNative} from '../services/native'
import {invoke} from '@tauri-apps/api/core'
const q=ref(''),category=ref('全部'),limit=ref(20)
const entries=[
 {title:'间隔号 ·',code:'zzdot / jiangehao',tip:'默认内置编码；输入后选择间隔号候选。也可搜索实际词条。',group:'符号'},
 {title:'Unicode 字符',code:'U4E00',tip:'大写 U 加十六进制编码，例如一。',group:'符号'},
 {title:'超级计算器',code:'V1+2',tip:'大写 V 加表达式，查看计算结果。',group:'工具'},
 {title:'数字金额大写',code:'R123',tip:'大写 R 加数字。',group:'工具'},
 {title:'当前日期',code:'/rq · orq',tip:'输出日期格式候选。',group:'日期时间'},
 {title:'当前时间',code:'/sj · osj',tip:'输出时间候选。',group:'日期时间'},
 {title:'农历',code:'/nl · onl',tip:'查看农历日期。',group:'日期时间'},
 {title:'星期',code:'/xq · oxq',tip:'查看今天是星期几。',group:'日期时间'},
 {title:'日期和时间',code:'/dt · odt',tip:'输出日期及时间。',group:'日期时间'},
 {title:'输入统计',code:'/tj · /rtj · /ztj · /ytj',tip:'分别查询生涯、日、周、月统计。',group:'工具'},
 {title:'中英文标点切换',code:'Ctrl + Shift + 3',tip:'独立切换中英文标点。',group:'快捷键'},
 {title:'候选翻页',code:'- / =',tip:'上一页 / 下一页。',group:'快捷键'},
 {title:'候选上屏',code:'Space',tip:'选中候选后按空格上屏。',group:'快捷键'},
 {title:'取消输入',code:'Esc',tip:'取消当前输入。',group:'快捷键'},
 {title:'输入法切换',code:'Win + Space',tip:'在 Windows 中选择 Cree IME。',group:'快捷键'},
 {title:'应用规则',code:'.exe',tip:'设置进程初始中文或英文，保存后应用部署。',group:'设置'},
 {title:'快捷短语与公式',code:'LaTeX / 公式环境',tip:'搜索输出内容或对应编码。修改后重新部署。',group:'设置'}
]
const categories=['全部','符号','工具','日期时间','快捷键','设置','词条']
const all=computed(()=>[...entries,...livePhrases.value.map(p=>({title:p.value,code:p.code,tip:p.group+'：输入编码后选择候选',group:'词条'}))])
const filtered=computed(()=>all.value.filter(p=>(category.value==='全部'||p.group===category.value)&&[p.title,p.code,p.tip,p.group].join(' ').toLowerCase().includes(q.value.trim().toLowerCase())))
watch([q,category],()=>limit.value=20)
async function copy(v:string){try{if(isNative)await invoke('copy_phrase',{value:v});else await navigator.clipboard.writeText(v);notice.value='已复制'}catch(e){error.value=String(e)}}
onMounted(refreshPhrases)
</script><template><section class="page"><h1>使用教程</h1><div class="search"><Search :size="18"/><input v-model="q" placeholder="搜索 ·、间隔号、公式、编码…"/></div><div class="chips"><button v-for="g in categories" :key="g" :class="{selected:category===g}" @click="category=g">{{g}}</button></div><div class="panel"><div v-for="(g,i) in filtered.slice(0,limit)" :key="i" class="guide-row"><div class="page-heading"><strong>{{g.title}}</strong><button class="icon-button" title="复制编码" @click="copy(g.code)"><Copy :size="15"/></button></div><code>{{g.code}}</code><small>{{g.tip}}</small></div><p v-if="!filtered.length" class="empty">没有匹配结果</p><button v-if="filtered.length>limit" class="more" @click="limit+=20">显示更多</button></div><small>万象默认功能说明；个别指令受输入方案和用户配置影响。</small></section></template>