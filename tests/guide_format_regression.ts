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
