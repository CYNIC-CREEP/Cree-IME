// Shared by the offline manual and the read-only rows in Shortcuts.
// Keep aliases separate so each one can be copied on its own.
type Shortcut = [title:string, ...codes:string[]]

export const dateCodes:Shortcut[]=[
  ['当前日期','/rq','orq'],['当前时间','/sj','osj'],['日期和时间','/dt','odt'],
  ['星期','/xq','oxq'],['今年第几周','/ww','oww'],['农历','/nl','onl'],
  ['节气','/jq','ojq'],['节日','/jr','ojr'],['问候语','/day','oday'],
  ['时间戳','/tt','ott']
]

export const statisticsCodes:Shortcut[]=[
  ['累计输入统计','/tj'],['本机累计统计','/btj'],['今天的统计','/rtj'],
  ['近 7 天统计','/ztj'],['近 30 天统计','/ytj'],['近 365 天统计','/ntj']
]

export const expressionCodes:Shortcut[]=[
  ['表情','/bq','/biaoqing','/emoji'],
  ['颜文字','/ywz','/yanwenzi'],
  ['常用符号','/fh','/fuhao']
]

export function shortcutRows(list:Shortcut[]):[string,string][]{
  return list.map(([label,...codes])=>[label,codes.join('、')])
}
