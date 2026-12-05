// Pure display helpers; the stored Rime value is never rewritten here.
export function guideGroup(group:string):string {
 const aliases:Record<string,string>={'自定义／上游':'自定义','自定义/上游':'自定义','自定义 / 上游':'自定义','数学符号':'符号','代码模板':'代码短语'}
 return Object.hasOwn(aliases,group)?aliases[group]:group
}
export function guideCodes(code:string):string[] {
 if(code==='- / =')return ['-','=']
 return [...new Set(code.split(' · ').map(s=>s.trim()).filter(Boolean))]
}
export function compactValue(value:string):string {
 return value.replace(/\r\n|\r|\n/g,' ↵ ')
}
export const formulaTips:Record<string,string>={
 ltinline:'行内公式：光标尝试定位在两个美元符号之间。',
 ltblock:'块级公式：包含真实换行，光标尝试定位在中间空行。',
 ltinlineb:'括号式行内公式：光标尝试定位在括号之间。',
 ltblockb:'括号式块级公式：光标尝试定位在中间空行。',
 ltfracempty:'空分式：光标尝试定位在第一个参数。',
 ltsqrtempty:'空根号：光标尝试定位在根号参数内。',
 lttextempty:'空文本公式：光标尝试定位在文本参数内。',
 ltboxedempty:'空方框公式：光标尝试定位在参数内。'
}
