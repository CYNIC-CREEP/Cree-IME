import type {Builtin,Page} from './types';
export const VERSION='V0.01';
export const navigation:{id:Page;label:string;icon:string;section:string}[]=[
{id:'home',label:'首页',icon:'home',section:'概览'},{id:'search',label:'功能查询',icon:'search',section:'概览'},
{id:'appearance',label:'外观主题',icon:'palette',section:'输入体验'},{id:'input',label:'输入设置',icon:'sliders',section:'输入体验'},{id:'keys',label:'快捷键',icon:'keyboard',section:'输入体验'},{id:'rules',label:'应用规则',icon:'apps',section:'输入体验'},
{id:'dictionary',label:'词库管理',icon:'book',section:'知识与词库'},{id:'phrases',label:'快捷短语',icon:'code',section:'知识与词库'},{id:'math',label:'数学公式',icon:'sigma',section:'知识与词库'},
{id:'stats',label:'输入统计',icon:'chart',section:'系统'},{id:'backup',label:'备份恢复',icon:'archive',section:'系统'},{id:'updates',label:'更新中心',icon:'refresh',section:'系统'},{id:'advanced',label:'高级设置',icon:'settings',section:'系统'}];
const rows: [string,string,string,string][]=[
['计算器','V1+2*3','四则运算','7'],['计算器','V(12+8)*5','括号运算','100'],['计算器','V2^10','幂运算','1024'],['计算器','Vsqrt(144)','平方根','12'],['计算器','Vfact(5)','阶乘','120'],['计算器','Vmod(17,5)','取余','2'],['计算器','Vnrt(27,3)','三次方根','3'],['计算器','V3w+2q','数量级运算','32000'],['计算器','Vyyec(1,2,-3)','二次方程','1、-3'],['计算器','Vjzzh(255,10,16)','进制转换','FF'],['计算器','Vvar(1,2,3)','方差','以实际候选为准'],
...([['/rq','日期'],['/sj','时间'],['/dt','日期和时间'],['/nl','农历'],['/xq','星期'],['/ww','年内周数'],['/jq','节气'],['/jr','节日'],['/tt','时间戳'],['N20270630','指定年月日'],['N0601','当年6月1日']] as [string,string][]).map(([c,t]):[string,string,string,string]=>['日期时间',c,t,'动态候选']),
['Unicode','U03B1','希腊字母','α'],['Unicode','U221E','无穷','∞'],['Unicode','U4E2D','汉字','中'],['Unicode','U1F600','表情','😀'],['Unicode','U00B7','间隔号','·（需核实）'],
['数字转换','R1234','中文数字及人民币大写','转换候选'],['数字转换','R255','进制转换','转换候选'],['数字转换','R12345','科学计数法','转换候选'],['数字转换','R16:9','比例转换','以实际候选为准'],
...([['/rtj','今日'],['/ztj','本周'],['/ytj','本月'],['/ntj','本年'],['/tj','历史总统计'],['/btj','本机累计统计']] as [string,string][]).map(([c,t]):[string,string,string,string]=>['输入统计',c,t,'动态候选']),
...([['/sx','数学符号','∑ ∫ √ ∞'],['/xl','小写希腊字母','α β γ'],['/xld','大写希腊字母','Α Β Γ'],['/jt','箭头','→ ← ↔'],['/sb','上标','¹ ² ³'],['/xb','下标','₁ ₂ ₃'],['/dy','大于','≥'],['/xy','小于','≤'],['/yw','因为','∵'],['/sy','所以','∴']] as [string,string,string][]).map(([c,t,e]):[string,string,string,string]=>['内置符号',c,t,e])];
export const builtins:Builtin[]=rows.map(([group,code,title,example])=>({group,code,title,example}));
export const shortcuts=[['左 Shift','commit_code · 原样上屏并切换'],['右 Shift','inline_ascii · 临时英文'],['Ctrl + Shift + 3','中英文标点独立切换'],['Ctrl + `','万象状态面板'],['1–6 / Space','选择候选词'],['7–0','保留声调筛选'],['- / =','候选翻页'],['Enter / Esc','原样提交 / 取消'],['Win + Space','切换系统输入法']];
export const issues=[['Typora 多行公式上屏','实时编辑模式异常，尚未定位根因'],['默认品牌图标','固定小狼毫标识尚未替换'],['焦点切换图标','离开文本输入焦点可能恢复原版 A']];
