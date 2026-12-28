import {dateCodes,expressionCodes,statisticsCodes} from './shortcuts'
import emojiTable from '../../../presets/pinyin_extras.tsv?raw'
export const guideEntries=[
 {title:'加号 +',code:'jia · jiahao',tip:'中文模式直接输入完整拼音，选择 +。键盘 Shift + = 也可。',group:'数学符号'},
 {title:'减号 − / -',code:'jian · jianhao · jianqu',tip:'数学减号 − 和半角连字符 - 均可选。',group:'数学符号'},
 {title:'乘号 ×',code:'cheng · chengyi · chenghao',tip:'输入拼音，选乘号 ×。',group:'数学符号'},
 {title:'除号 ÷',code:'chu · chuyi · chuhao',tip:'输入拼音，选除号 ÷。',group:'数学符号'},
 {title:'加减乘除 + − × ÷',code:'jiajianchengchu',tip:'一次查询四种运算符。',group:'数学符号'},
 {title:'Unicode 字符',code:'U4E00',tip:'大写 U 加十六进制编码，例如一。',group:'符号'},
 {title:'超级计算器',code:'V1+2',tip:'大写 V 加表达式，查看计算结果。',group:'工具'},
 {title:'数字金额大写',code:'R123',tip:'大写 R 加数字。',group:'工具'},
 ...dateCodes.flatMap(([title,...codes])=>codes.map(code=>({title,code,tip:'输入编码，选择需要的格式。',group:'日期时间'}))),
 ...statisticsCodes.map(([title,code])=>({title,code,tip:'在候选窗里查看'+title+'。',group:'工具'})),
 ...expressionCodes.flatMap(([title,...codes])=>codes.map(code=>({title,code,tip:'输入后选取，也可直接接拼音搜索。',group:title==='常用符号'?'符号':'表情'}))),
 {title:'中英文标点切换',code:'Ctrl + Shift + 3',tip:'独立切换中英文标点。',group:'快捷键'},
 {title:'候选翻页',code:'- / =',tip:'上一页 / 下一页。',group:'快捷键'},
 {title:'英文单词补全',code:'左 Shift',tip:'在「输入」开启英文单词补全并应用。按默认设置，轻按左 Shift 切换中英文。',group:'快捷键'},
 {title:'右 Shift 临时切换',code:'右 Shift',tip:'默认轻按右 Shift 临时切换一次。已有待确认的字母时，原样写入并保留原来的语言。',group:'快捷键'},
 {title:'专业词库',code:'ciyuanyusuan',tip:'专业术语可直接通过普通拼音查询，例如词元预算。个人词库支持带声调拼音 TSV。',group:'工具'},
 {title:'候选上屏',code:'Space',tip:'选中候选后按空格上屏。',group:'快捷键'},
 {title:'取消输入',code:'Esc',tip:'取消当前输入。',group:'快捷键'},
 {title:'输入法切换',code:'Win + Space',tip:'在 Windows 中选择 Cree IME。',group:'快捷键'},
]
const emojiNames:Record<string,string>={kaixin:'开心',shangxin:'伤心',shagnxin:'伤心（误输）',weiqu:'委屈',tietie:'贴贴',maimeng:'卖萌',chigua:'吃瓜',goutou:'狗头',shengrikuaile:'生日快乐',jiayou:'加油',xiexie:'谢谢'}
export const emojiEntries=emojiTable.trim().split(/\r?\n/).map(row=>{
  const [raw,...values]=row.split('\t')
  const code=raw.replace(/ /g,'')
  return {title:[emojiNames[code],...values.filter(Boolean)].filter(Boolean).join('  '),code,tip:'输入完整拼音。可在「输入」里调整表情类型和数量。',group:'表情'}
})
