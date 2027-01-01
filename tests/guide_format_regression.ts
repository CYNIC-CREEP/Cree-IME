import { useDarkInk } from '../settings/src/services/colorContrast'
import {plainCode,wordMatches} from '../settings/src/services/vocabulary'
import {manual,searchManual} from '../settings/src/services/manual'
import {guideGroup,guideCodes,compactValue,formulaTips} from '../settings/src/services/guide-format'
function check(v:boolean,label:string){if(!v)throw new Error(label)}
check(guideGroup('自定义／上游')==='自定义','upstream alias')
check(guideGroup('数学符号')==='符号','math alias')
check(guideGroup('我的分类')==='我的分类'&&guideGroup('toString')==='toString','custom category preserved')
check(JSON.stringify(guideCodes('jia · jiahao · jia'))==='["jia","jiahao"]','split aliases only')
check(JSON.stringify(guideCodes('Ctrl + Shift + 3'))==='["Ctrl + Shift + 3"]','chord intact')
check(JSON.stringify(guideCodes('- / ='))==='["-","="]','page aliases')
check(guideCodes('   ').length===0,'empty alias')
check(compactValue('$$\r\n\r\n$$')==='$$ ↵  ↵ $$','CRLF display')
check(compactValue('\\frac{}{}')==='\\frac{}{}','literal escape unchanged')
check(Object.keys(formulaTips).length===8&&!!formulaTips.ltinline,'formula tips')
console.log('PASS: 10 guide formatting and alias assertions')

// Check live, offline manual data and the same search function the page uses.
const sections=new Set<string>()
const topics=new Set<string>()
for (const section of manual) {
 check(!sections.has(section.id)&&!!section.title&&section.topics.length>0,'manual category '+section.id)
 sections.add(section.id)
 for (const topic of section.topics) {
  check(!topics.has(topic.id)&&!!topic.title&&topic.rows.length>0,'manual topic '+topic.id)
  topics.add(topic.id)
  const labels=topic.rows.map(row=>row[0])
  check(labels.length===new Set(labels).size&&topic.rows.every(row=>row.every(cell=>cell.trim()!=='')),'table '+topic.id)
  check(!JSON.stringify(topic).includes('·'),'manual separators '+topic.id)
  check(searchManual(topic.title).some(s=>s.topics.includes(topic)),'find by title '+topic.id)
 }
}
const finds=(query:string,id:string)=>searchManual(query).some(s=>s.topics.some(t=>t.id===id))
for(const [query,id] of [
 ['／ＢＱ','express'],['/biaoqing','express'],['/emoji','express'],['/ywz','express'],['/yanwenzi','express'],
 ['/fh','express'],['/fuhao','express'],['/bqha','express-search'],['/ywzwuyu','express-search'],
 ['/fhjiantou','express-search'],['/rm','name-input'],['/renming','name-input'],['u/v','uv'],
 ['Ctrl + Shift + N','coin'],['ctrlshiftn','coin'],['Ctrl+Shift+3','punctuation'],['GitHub项目','mixed-sentence'],
 ['/ztj','utilities'],['/ytj','utilities'],['/ntj','utilities'],['/jr','dates'],['shvrvfa','uv'],['检查读音','add-name'],
 ['快捷短语','shortcut-phrase'],['记事本 跳动','preedit'],['恢复 已隐藏','manage'],['备份','backup']
])check(finds(query,id),'manual search '+query)
const instructions=manual.flatMap(section=>section.topics).flatMap(topic=>topic.rows)
for(const [code,period] of [['/ztj','7'],['/ytj','30'],['/ntj','365']]){
 check(instructions.some(([label,value])=>value===code&&label.includes('近 '+period+' 天')),'rolling statistics '+code)
}
check(searchManual('不存在的手册词条777').length===0&&searchManual('  ').length===0,'no stale results')
console.log('PASS: offline manual search and tables, '+sections.size+' categories, '+topics.size+' topics')

// Both imported groups and quick phrases are routes inside the vocabulary page.
const allTopics=manual.flatMap(section=>section.topics)
for(const id of ['shortcut-phrase','manage-phrases','formula']){
 check(allTopics.find(t=>t.id===id)?.where?.startsWith('词库 → 短语')===true,'phrase destination '+id)
}
for(const id of ['personal','packs','coin']){
 check(allTopics.find(t=>t.id===id)?.where==='词库 → 个人词库','personal destination '+id)
}
check(finds('导入词库','packs')&&finds('保存为分组','packs'),'group management discoverable')
check(!JSON.stringify(manual).includes('关于 → 重启输入法服务'),'removed restart shortcut')
check(!JSON.stringify(manual).includes('词库 → 导入词库'),'removed import tab')
const original={word:'旅行',code:'lǚ xíng'}
for(const query of ['旅','旅行','lvxing','lv xing','lǚ','xíng']){
 check(wordMatches(original,query,plainCode(query)),'personal search '+query)
}
check(!wordMatches(original,'lu',plainCode('lu')),'respect u and v in dictionary search')
check(!wordMatches(original,"'",plainCode("'")),'empty romanization is not a wildcard')
check(original.code==='lǚ xíng','keep original tone marks')
console.log('PASS: merged vocabulary, phrase and diagnostics destinations, personal search')

// Keep discoverable help in sync with the interactive V0.44 routes.
const topicText=(id:string)=>JSON.stringify(allTopics.find(t=>t.id===id)??{})
check(finds('万象 Base','built-in')&&finds('文件名','built-in'),'dictionary browser route')
check(!topicText('built-in').includes('查看词库文件'),'remove obsolete dictionary accordion')
check(finds('搜索','manage')||finds('弹窗','manage'),'candidate dialog search')
check(topicText('manage').includes('弹窗上方')&&!topicText('manage').includes('展开'),'candidate modal route')
check(!topicText('app-rules').includes('更多设置')&&!topicText('preedit').includes('更多设置'),'always visible app options')
check(topicText('common-keys').includes('直接查看'),'always visible shortcuts')
check(finds('姓名简拼','name-input') && finds('/rmoyx','name-input') && finds('zxm','name-input'),'name initials')
check(finds('同音姓名排序','name-manage')&&topicText('name-input').includes('全拼和简拼共用顺序'),'local name preference')
console.log('PASS: V0.44 manual routes for candidate dialogs, Base browser, initials and visible controls')

// Black and white have equal contrast near #757575. A brightness shortcut
// misclassifies saturated red and blue even with the same channel total.
for (const [color, dark] of Object.entries({
  '#222222': false, '#757575': false, '#767676': true, '#F5F5F5': true,
  '#C1BE5C': true, '#cfc98c': true, '#ff0000': true, '#0000ff': false,
  '#00ff00': true, '#000000': false, '#ffffff': true,
})) check(useDarkInk(color) === dark, 'swatch contrast ' + color)
console.log('PASS: candidate theme color code contrast')
check(finds('误选','learning') && topicText('learning').includes('撤销这一次学习') &&
 topicText('learning').includes('Shift + Delete'),'immediate undo and explicit forget distinguished')
