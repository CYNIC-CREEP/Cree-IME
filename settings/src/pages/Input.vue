<script setup lang="ts">
import {ref,onMounted} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import CreeSelect from '../components/CreeSelect.vue'
import CreeSwitch from '../components/CreeSwitch.vue'
import HelpTip from '../components/HelpTip.vue'
import CandidateRules from '../components/CandidateRules.vue'
import {act,status,isNative,busy} from '../services/native'
const choices=[{value:'toggle',label:'空闲时切换中英文'},{value:'temporary',label:'临时切换一次'},{value:'commit_text',label:'确认候选后切换'},{value:'commit_code',label:'输出拼音后切换'},{value:'clear',label:'取消输入后切换'},{value:'noop',label:'不切换'}]
const hints:Record<string,string>={commit_code:'输出原始拼音，然后切换中英文。',commit_text:'确认当前候选，再切换中英文。',toggle:'仅在没有待确认输入时持续切换中英文。',temporary:'有待确认内容时原始编码直接上屏，保持原语言；空闲时临时切换，完成一次输入后恢复。',clear:'清除未上屏内容，再切换。',noop:'不执行中英文切换。'}
const correction=ref(''),correctionError=ref('')
const lastMode=ref('basic')
async function loadCorrection(){
 if(isNative)try{correction.value=await invoke<string>('read_pinyin_correction');if(correction.value==='basic'||correction.value==='enhanced')lastMode.value=correction.value;correctionError.value=''}catch(e){correctionError.value=String(e)}
}
onMounted(loadCorrection)
async function saveCorrection(mode:string){
 if(mode==='custom')return
 if(await act('set_pinyin_correction',{mode},'已保存，请应用部署'))await loadCorrection()
}
const panelKey=ref('Control+grave')
const panelKeys=[{value:'Control+grave',label:'Ctrl + `'},...['F9','F10','F11'].map(k=>({value:'Control+Shift+'+k,label:'Ctrl + Shift + '+k}))]
async function loadPanel(){if(isNative)try{panelKey.value=await invoke<string>('panel_hotkey')}catch{}}
onMounted(loadPanel)
async function savePanel(key:string){if(await act('set_panel_hotkey',{key},'已保存，请应用部署'))await loadPanel()}
async function resetKeys(){await savePanel('Control+grave');await act('set_input_option',{key:'Shift_L',value:'commit_code'},'已恢复，请应用部署');await act('set_input_option',{key:'Shift_R',value:'temporary'},'已恢复，请应用部署')}
const keys=[{name:'中英文标点',keys:['Ctrl','Shift','3']},{name:'候选翻页',keys:['-','=']},{name:'声调筛选',keys:['7','8','9','0']}]
function save(key:string,value:string|boolean|number){void act('set_input_option',{key,value},'已保存，请应用部署')}
</script><template><section class="page input-page"><div class="page-heading"><h1>输入</h1></div>
<h2 class="section-label">中英文切换</h2><div class="panel">
<div v-for="item in [{key:'Shift_L',label:'左 Shift',value:status?.shift_l??'commit_code'},{key:'Shift_R',label:'右 Shift',value:status?.shift_r??'temporary'}]" :key="item.key" class="setting"><span class="field-label">{{item.label}}<HelpTip :text="hints[item.value]??'短按 Shift 切换'"/></span><CreeSelect :model-value="item.value" :options="choices" :label="item.label" :disabled="!isNative||busy||!status" @update:model-value="save(item.key,String($event))"/></div>
<div class="setting"><span class="field-label">跨应用状态同步<HelpTip text="开启后，各会话共享中英文状态，可能影响应用独立规则。默认关闭。"/></span><CreeSwitch :model-value="status?.global_ascii??false" label="跨应用状态同步" :disabled="!isNative||busy||!status" @update:model-value="save('global_ascii',$event)"/></div>
<div class="setting"><span class="field-label">记忆各应用中英文状态<HelpTip text="规则决定首次进入时的语言。开启后，服务运行期间记忆该应用最近的持续中英文状态，临时 Shift 不计入；全局同步优先，服务重启或重新部署时清空记忆。默认关闭。"/></span><CreeSwitch :model-value="status?.remember_app_language??false" label="记忆各应用中英文状态" :disabled="!isNative||busy||!status||!!status?.global_ascii" @update:model-value="save('remember_app_language',$event)"/></div></div>
<h2 class="section-label">输入辅助</h2><div class="panel"><div class="setting"><span class="field-label">英文单词补全<HelpTip text="默认关闭，英文直通。主动开启并应用后可联想单词；覆盖升级保留你的选择。"/></span><CreeSwitch label="英文单词补全" :model-value="status?.english_completion??false" :disabled="!isNative||busy||!status" @update:model-value="save('english_completion',$event)"/></div>
<div class="setting"><span class="field-label">拼音纠错<HelpTip text="在全拼候选中提供漏打、多打、错键和颠倒字母的建议。保留原始拼音，不自动上屏。"/></span>
<span v-if="correction==='custom'">使用自定义方案</span>
<CreeSwitch v-else label="拼音纠错" :model-value="!!correction&&correction!=='off'" :disabled="!isNative||busy||!correction" @update:model-value="saveCorrection($event?lastMode:'off')"/></div>
<div v-if="correctionError" role="alert">{{correctionError}}</div></div>
<CandidateRules/>
<h2 class="section-label">表情</h2><div class="panel">
<div class="setting"><span class="field-label">Windows 表情面板<HelpTip text="使用系统面板搜索表情、GIF、颜文字和符号。可用内容及剪贴板历史由 Windows 管理。"/></span><span class="keycaps"><kbd>Win</kbd><kbd>.</kbd></span></div>
<div class="setting"><span class="field-label">Emoji 表情<HelpTip text="控制 Cree 新增表情候选；万象原有表情功能独立。"/></span><CreeSwitch label="Emoji 表情" :model-value="status?.cree_emoji??true" :disabled="!isNative||busy||!status" @update:model-value="save('cree_emoji',$event)"/></div>
<div class="setting"><span>颜文字</span><CreeSwitch label="颜文字" :model-value="status?.cree_kaomoji??true" :disabled="!isNative||busy||!status" @update:model-value="save('cree_kaomoji',$event)"/></div>
<div class="setting"><span class="field-label">额外候选数量<HelpTip text="控制 Cree 新增表情候选的数量，不改变普通汉字候选数量。"/></span><CreeSelect label="额外候选数量" :model-value="status?.cree_extra_count??2" :options="[{label:'1 个',value:1},{label:'2 个',value:2}]" :disabled="!isNative||busy||!status" @update:model-value="save('cree_extra_count',Number($event))"/></div>
</div>
<h2 class="section-label">兼容性</h2><div class="panel"><div class="setting"><span class="field-label">Typora 行内预编辑<HelpTip text="多行上屏异常时可尝试关闭，不影响其他应用。"/></span><CreeSwitch :model-value="status?.typora_inline??true" label="Typora 行内预编辑" :disabled="!isNative||busy||!status" @update:model-value="save('typora_inline',$event)"/></div></div>
<h2 class="section-label">快捷键</h2><div class="panel"><div class="setting"><span class="field-label">状态面板<HelpTip text="通过该快捷键打开输入状态与方案菜单，修改快捷键后需要应用部署。"/></span><CreeSelect :model-value="panelKey" :options="panelKeys" label="状态面板快捷键" :disabled="!isNative||busy" @update:model-value="savePanel(String($event))"/></div><div class="setting"><span>恢复快捷键默认值</span><button class="primary" :disabled="!isNative||busy" @click="resetKeys">恢复</button></div><div v-for="item in keys" :key="item.name" class="setting"><span>{{item.name}}</span><span class="keycaps"><kbd v-for="key in item.keys" :key="key">{{key}}</kbd></span></div></div></section></template>