import emojiTable from '../../../presets/pinyin_extras.tsv?raw'
export const guideEntries=[
 {title:'公式自动光标定位',code:'ltinline · ltblock · ltinlineb · ltblockb · ltfracempty · ltsqrtempty',tip:'TSF 支持时，空公式上屏后将光标放在公式内部；不支持的宿主保留文本及原光标。',group:'公式环境'},
 {title:'加号 +',code:'jia · jiahao',tip:'中文模式直接输入完整拼音，选择 +。键盘 Shift + = 也可。',group:'数学符号'},
 {title:'减号 − / -',code:'jian · jianhao · jianqu',tip:'数学减号 − 和半角连字符 - 均可选。',group:'数学符号'},
 {title:'乘号 ×',code:'cheng · chengyi · chenghao',tip:'直接输入拼音，选择真正的乘号 ×（不是 *）。',group:'数学符号'},
 {title:'除号 ÷',code:'chu · chuyi · chuhao',tip:'直接输入拼音，选择真正的除号 ÷（不是 /）。',group:'数学符号'},
 {title:'加减乘除 + − × ÷',code:'jiajianchengchu',tip:'一次查询四种运算符。',group:'数学符号'},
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
 {title:'英文单词补全',code:'左 Shift',tip:'输入设置开启英文补全并应用后，正常切换英文即可出现单词候选；左 Shift 返回中文。关闭开关恢复英文直通。',group:'快捷键'},
 {title:'右 Shift 临时切换',code:'右 Shift',tip:'短按右 Shift 临时切换另一种语言，上屏或取消后恢复原语言。英文直通时以空格、回车或 Esc 结束。',group:'快捷键'},
 {title:'专业词库',code:'ciyuanyusuan',tip:'专业术语可直接通过普通拼音查询，例如词元预算。个人词库支持带声调拼音 TSV。',group:'工具'},
 {title:'候选上屏',code:'Space',tip:'选中候选后按空格上屏。',group:'快捷键'},
 {title:'取消输入',code:'Esc',tip:'取消当前输入。',group:'快捷键'},
 {title:'输入法切换',code:'Win + Space',tip:'在 Windows 中选择 Cree IME。',group:'快捷键'},
 {title:'规则',code:'.exe',tip:'设置进程初始中文或英文，保存后应用部署。',group:'设置'},
]
const emojiNames:Record<string,string>={kaixin:'开心',shangxin:'伤心',shagnxin:'伤心（误输）',weiqu:'委屈',tietie:'贴贴',maimeng:'卖萌',chigua:'吃瓜',goutou:'狗头',shengrikuaile:'生日快乐',jiayou:'加油',xiexie:'谢谢'}
export const emojiEntries=emojiTable.trim().split(/\r?\n/).map(row=>{
  const [raw,...values]=row.split('\t')
  const code=raw.replace(/ /g,'')
  return {title:[emojiNames[code],...values.filter(Boolean)].filter(Boolean).join('  '),code,tip:'完整拼音 · 可在输入设置中调整表情类型与数量',group:'表情'}
})
