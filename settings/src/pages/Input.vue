<script setup lang="ts">
import {ref,onMounted} from 'vue'
import {ChevronDown} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import CreeSelect from '../components/CreeSelect.vue'
import CreeSwitch from '../components/CreeSwitch.vue'
import HelpTip from '../components/HelpTip.vue'
import CandidateRules from '../components/CandidateRules.vue'
import {act,status,isNative,busy} from '../services/native'
const choices=[{value:'toggle',label:'空闲时切换中英文'},{value:'temporary',label:'临时切换一次'},{value:'commit_text',label:'确认候选后切换'},{value:'commit_code',label:'输出拼音后切换'},{value:'clear',label:'取消输入后切换'},{value:'noop',label:'不切换'}]
const hints:Record<string,string>={commit_code:'输出原始拼音，然后切换中英文。',commit_text:'确认当前候选，再切换中英文。',toggle:'仅在没有待确认输入时持续切换中英文。',temporary:'有待确认内容时原始编码直接上屏，保持原语言；空闲时临时切换，完成一次输入后恢复。',clear:'清除未上屏内容，再切换。',noop:'不执行中英文切换。'}
const panelKey=ref('Control+grave')
const panelKeys=[{value:'Control+grave',label:'Ctrl + `'},...['F9','F10','F11'].map(k=>({value:'Control+Shift+'+k,label:'Ctrl + Shift + '+k}))]
async function loadPanel(){if(isNative)try{panelKey.value=await invoke<string>('panel_hotkey')}catch{}}
onMounted(loadPanel)
async function savePanel(key:string){if(await act('set_panel_hotkey',{key},'已保存，请应用部署'))await loadPanel()}
async function resetKeys(){if(await act('reset_shortcuts',{},'快捷键已恢复，请点击应用'))await loadPanel()}
// The switch remains the only focusable control. Forward clicks from the
// label or empty row area, never from the switch, help tip or a dropdown.
function clickSwitchRow(event: MouseEvent) {
 const element = event.target
 if (!(element instanceof Element) || element.closest('button,.help-tip,.cree-select,a,input')) return
 let row = element.closest('.setting')
 if (!row && element === event.currentTarget) {
  // Preserve the card's padding while making its left and right edges active.
  row = Array.from(element.querySelectorAll(':scope > .setting')).find(item => {
   const bounds = item.getBoundingClientRect()
   return event.clientY >= bounds.top && event.clientY < bounds.bottom
  }) ?? null
 }
 const toggle = row?.querySelector<HTMLButtonElement>(':scope > button.cree-switch:not(:disabled)')
 toggle?.click()
}
const showShortcuts=ref(false)
const keys=[{name:'中英文标点',keys:['Ctrl','Shift','3']},{name:'候选翻页',keys:['-','=']},{name:'声调筛选',keys:['7','8','9','0']}]
function save(key:string,value:string|boolean|number){void act('set_input_option',{key,value},'已保存，请应用部署')}
</script><template><section class="page input-page"><div class="page-heading"><h1>输入</h1></div>
<h2 class="section-label">中英文输入</h2><div class="panel" @click="clickSwitchRow">
<div v-for="item in [{key:'Shift_L',label:'左 Shift',value:status?.shift_l??'commit_code'},{key:'Shift_R',label:'右 Shift',value:status?.shift_r??'temporary'}]" :key="item.key" class="setting"><span class="field-label">{{item.label}}<HelpTip :text="hints[item.value]??'短按 Shift 切换'"/></span><CreeSelect :model-value="item.value" :options="choices" :label="item.label" :disabled="!isNative||busy||!status" @update:model-value="save(item.key,String($event))"/></div>
<div class="setting"><span class="field-label">跨应用状态同步<HelpTip text="开启后，各会话共享中英文状态，可能影响应用独立规则。默认关闭。"/></span><CreeSwitch :model-value="status?.global_ascii??false" label="跨应用状态同步" :disabled="!isNative||busy||!status" @update:model-value="save('global_ascii',$event)"/></div>
<div class="setting"><span class="field-label">记忆各应用中英文状态<HelpTip text="规则决定首次进入时的语言。开启后，服务运行期间记忆该应用最近的持续中英文状态，临时 Shift 不计入；全局同步优先，服务重启或重新部署时清空记忆。默认关闭。"/></span><CreeSwitch :model-value="status?.remember_app_language??false" label="记忆各应用中英文状态" :disabled="!isNative||busy||!status||!!status?.global_ascii" @update:model-value="save('remember_app_language',$event)"/></div>
<div class="setting"><span class="field-label">英文单词补全<HelpTip text="默认关闭，英文直通。主动开启并应用后可联想单词；覆盖升级保留你的选择。"/></span><CreeSwitch label="英文单词补全" :model-value="status?.english_completion??false" :disabled="!isNative||busy||!status" @update:model-value="save('english_completion',$event)"/></div>
<div class="setting"><span class="field-label">U/V 智能兼容<HelpTip :text="status?.cree_uv===null?'当前使用自定义拼音规则，已保留原设置。':'全拼时，输入 nuhai 也能找到女孩，输入 luyou 也能找到旅游。'"/></span><CreeSwitch label="U/V 智能兼容" :model-value="status?.cree_uv===true" :disabled="!isNative||busy||!status||status.cree_uv===null" @update:model-value="save('cree_uv',$event)"/></div>
</div>
<CandidateRules/>
<h2 class="section-label">表情</h2><div class="panel" @click="clickSwitchRow">
<div class="setting"><span class="field-label">Windows 表情面板<HelpTip text="使用系统面板搜索表情、GIF、颜文字和符号。可用内容及剪贴板历史由 Windows 管理。"/></span><span class="keycaps"><kbd>Win</kbd><kbd>.</kbd></span></div>
<div class="setting"><span class="field-label">Emoji 表情<HelpTip text="输入 /bq 挑表情，也可以用 /bqku 搜索。"/></span><CreeSwitch label="Emoji 表情" :model-value="status?.cree_emoji??true" :disabled="!isNative||busy||!status" @update:model-value="save('cree_emoji',$event)"/></div>
<div class="setting"><span class="field-label">颜文字<HelpTip text="输入 /ywz 挑颜文字，也可以用 /ywzkaixin 搜索。"/></span><CreeSwitch label="颜文字" :model-value="status?.cree_kaomoji??true" :disabled="!isNative||busy||!status" @update:model-value="save('cree_kaomoji',$event)"/></div>
<div class="setting"><span class="field-label">额外候选数量<HelpTip text="只限制平时打字时附带的表情和颜文字。使用快捷指令时可以翻页。"/></span><CreeSelect label="额外候选数量" :model-value="status?.cree_extra_count??2" :options="[{label:'1 个',value:1},{label:'2 个',value:2}]" :disabled="!isNative||busy||!status" @update:model-value="save('cree_extra_count',Number($event))"/></div>
</div>
<h2 class="section-label">快捷键</h2><div class="panel"><div class="setting"><span class="field-label">状态面板<HelpTip text="通过该快捷键打开输入状态与方案菜单，修改快捷键后需要应用部署。"/></span><CreeSelect :model-value="panelKey" :options="panelKeys" label="状态面板快捷键" :disabled="!isNative||busy" @update:model-value="savePanel(String($event))"/></div><div class="setting"><span class="field-label">恢复默认快捷键<HelpTip text="恢复左右 Shift 和状态面板的默认快捷键，保留其他自定义按键。"/></span><button class="primary" :disabled="!isNative||busy" @click="resetKeys">恢复</button></div><button type="button" class="setting section-toggle" :aria-expanded="showShortcuts" @click="showShortcuts=!showShortcuts">常用快捷键<ChevronDown :size="16" :class="{flipped:showShortcuts}"/></button>
<template v-if="showShortcuts"><div v-for="item in keys" :key="item.name" class="setting"><span>{{item.name}}</span><span class="keycaps"><kbd v-for="key in item.keys" :key="key">{{key}}</kbd></span></div></template></div></section></template>
<style scoped>
.setting:has(> .cree-switch:not(:disabled)) { cursor: pointer; }
</style>