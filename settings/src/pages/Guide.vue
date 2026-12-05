<script setup lang="ts">
import {computed,ref,onMounted,watch} from 'vue'
import {Search,Copy} from 'lucide-vue-next'
import {livePhrases,refreshPhrases,notice,error,isNative} from '../services/native'
import {invoke} from '@tauri-apps/api/core'
import emojiTable from '../../../presets/pinyin_extras.tsv?raw'
defineProps<{embedded?:boolean}>()
const q=ref(''),category=ref('全部'),limit=ref(20)
const entries=[
 {title:'公式自动光标定位',code:'ltinline · ltblock · ltinlineb · ltblockb · ltfracempty · ltsqrtempty',tip:'TSF 支持时，空公式上屏后将光标放在公式内部；不支持的宿主保留文本及原光标。',group:'公式环境'},
 {title:'加号 +',code:'jia · jiahao',tip:'中文模式直接输入完整拼音，选择 +。键盘 Shift + = 也可。',group:'数学符号'},
 {title:'减号 − / -',code:'jian · jianhao · jianqu',tip:'数学减号 − 和半角连字符 - 均可选。',group:'数学符号'},
 {title:'乘号 ×',code:'cheng · chengyi · chenghao',tip:'直接输入拼音，选择真正的乘号 ×（不是 *）。',group:'数学符号'},
 {title:'除号 ÷',code:'chu · chuyi · chuhao',tip:'直接输入拼音，选择真正的除号 ÷（不是 /）。',group:'数学符号'},
 {title:'加减乘除 + − × ÷',code:'jiajianchengchu',tip:'一次查询四种运算符。',group:'数学符号'},
 {title:'间隔号 ·',code:'zzdot / jiangehao',tip:'中文半角标点状态下按反引号键，再按数字 3。也可输入以下编码。',group:'符号'},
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
 {title:'英文单词补全',code:'Shift',tip:'输入设置开启英文补全并应用后，正常切换英文即可出现单词候选，再按 Shift 返回中文。关闭开关恢复英文直通。',group:'快捷键'},
 {title:'右 Shift 临时英文',code:'右 Shift',tip:'拼音尚未上屏时短按，临时英文编辑；结束组合后恢复中文。空闲时为普通切换。',group:'快捷键'},
 {title:'专业词库',code:'ciyuanyusuan',tip:'专业术语可直接通过普通拼音查询，例如词元预算。个人词库支持带声调拼音 TSV。',group:'工具'},
 {title:'候选上屏',code:'Space',tip:'选中候选后按空格上屏。',group:'快捷键'},
 {title:'取消输入',code:'Esc',tip:'取消当前输入。',group:'快捷键'},
 {title:'输入法切换',code:'Win + Space',tip:'在 Windows 中选择 Cree IME。',group:'快捷键'},
 {title:'规则',code:'.exe',tip:'设置进程初始中文或英文，保存后应用部署。',group:'设置'},
 {title:'快捷短语与公式',code:'LaTeX / 公式环境',tip:'搜索输出内容或对应编码。修改后重新部署。',group:'设置'}
]
const splitCodes=(code:string)=>code==='zzdot / jiangehao'?['zzdot','jiangehao']:code==='- / ='?['-','=']:code.split(' · ')
const referenceGroups=new Set(['编程术语','代码短语','希腊字母','高等数学','集合与逻辑','数集','LaTeX','公式环境','符号'])
const emojiNames:Record<string,string>={kaixin:'开心',shangxin:'伤心',shagnxin:'伤心（误输）',weiqu:'委屈',tietie:'贴贴',maimeng:'卖萌',chigua:'吃瓜',goutou:'狗头',shengrikuaile:'生日快乐',jiayou:'加油',xiexie:'谢谢'}
const emojiEntries=emojiTable.trim().split(/\r?\n/).map(row=>{
  const [raw,...values]=row.split('\t')
  const code=raw.replace(/ /g,'')
  return {title:[emojiNames[code],...values.filter(Boolean)].filter(Boolean).join('  '),code,tip:'完整拼音 · 可在输入设置中调整表情类型与数量',group:'表情'}
})
const all=computed(()=>[...entries,...emojiEntries,...livePhrases.value.filter(p=>referenceGroups.has(p.group)).map(p=>({title:p.value,code:p.code,tip:'输入编码后选择候选 · '+p.group,group:p.group}))])
const categories=computed(()=>['全部',...new Set(all.value.map(p=>p.group))])
const filtered=computed(()=>all.value.filter(p=>(category.value==='全部'||p.group===category.value)&&[p.title,p.code,p.tip,p.group].join(' ').toLowerCase().includes(q.value.trim().toLowerCase())))
watch([q,category],()=>limit.value=20)
async function copy(v:string){try{if(isNative)await invoke('copy_phrase',{value:v});else await navigator.clipboard.writeText(v);notice.value='已复制'}catch(e){error.value=String(e)}}
onMounted(refreshPhrases)
</script><template><section class="page"><h1 v-if="!embedded">使用教程</h1><div class="search"><Search :size="18"/><input v-model="q" placeholder="搜索 ·、间隔号、公式、编码…"/></div><div class="chips"><button v-for="g in categories" :key="g" :class="{selected:category===g}" @click="category=g">{{g}}</button></div><div class="panel"><div v-for="(g,i) in filtered.slice(0,limit)" :key="i" class="guide-row"><strong class="guide-title">{{g.title}}</strong><div class="code-chips"><button v-for="c in splitCodes(g.code)" :key="c"  :disabled="g.group==='设置'" title="复制此编码" @click="copy(c)"><code>{{c}}</code><Copy :size="13"/></button></div><small>{{g.tip}}</small></div><p v-if="!filtered.length" class="empty">没有匹配结果</p><button v-if="filtered.length>limit" class="more" @click="limit+=20">显示更多</button></div><small>内置短语与万象功能；个别指令受输入方案和用户配置影响。修改短语请切换至短语管理。</small></section></template>