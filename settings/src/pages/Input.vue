<script setup lang="ts">
import {RefreshCw} from 'lucide-vue-next'
import CreeSelect from '../components/CreeSelect.vue'
import CreeSwitch from '../components/CreeSwitch.vue'
import HelpTip from '../components/HelpTip.vue'
import {act,status,isNative,busy} from '../services/native'
const choices=[{value:'commit_code',label:'上屏编码并切换'},{value:'commit_text',label:'上屏候选并切换'},{value:'inline_ascii',label:'临时英文'},{value:'clear',label:'清除并切换'},{value:'noop',label:'不切换'}]
const hints:Record<string,string>={commit_code:'输出原始拼音，然后切换中英文。',commit_text:'确认当前候选，再切换中英文。',inline_ascii:'有未上屏内容时短按 Shift，临时编辑英文；结束组合后恢复中文。空闲时为普通切换。',clear:'清除未上屏内容，再切换。',noop:'不执行中英文切换。'}
const keys=[{name:'中英文标点',keys:['Ctrl','Shift','3']},{name:'状态面板',keys:['Ctrl','`']},{name:'候选翻页',keys:['-','=']},{name:'声调筛选',keys:['7','8','9','0']}]
function save(key:string,value:string|boolean|number){void act('set_input_option',{key,value},'已保存，请应用部署')}
</script><template><section class="page input-page"><div class="page-heading"><h1>输入</h1><button class="primary" :disabled="!isNative||busy" @click="act('deploy')"><RefreshCw :size="15"/>应用</button></div>
<h2 class="section-label">中英文切换</h2><div class="panel">
<div v-for="item in [{key:'Shift_L',label:'左 Shift',value:status?.shift_l??'commit_code'},{key:'Shift_R',label:'右 Shift',value:status?.shift_r??'inline_ascii'}]" :key="item.key" class="setting"><span class="field-label">{{item.label}}<HelpTip :text="hints[item.value]??'短按 Shift 切换'"/></span><CreeSelect :model-value="item.value" :options="choices" :label="item.label" :disabled="!isNative||busy||!status" @update:model-value="save(item.key,String($event))"/></div>
<div class="setting"><span class="field-label">跨应用状态同步<HelpTip text="开启后，各会话共享中英文状态，可能影响应用独立规则。默认关闭。"/></span><CreeSwitch :model-value="status?.global_ascii??false" label="跨应用状态同步" :disabled="!isNative||busy||!status" @update:model-value="save('global_ascii',$event)"/></div></div>
<h2 class="section-label">英文输入</h2><div class="panel"><div class="setting"><span class="field-label">英文单词补全<HelpTip text="开启并应用后，正常切换到英文即可联想单词；再按 Shift 返回中文。关闭后恢复英文直通，无额外快捷键。"/></span><CreeSwitch label="英文单词补全" :model-value="status?.english_completion??false" :disabled="!isNative||busy||!status" @update:model-value="save('english_completion',$event)"/></div><template v-if="status?.english_completion"><div class="setting"><span>候选排序</span><CreeSelect label="候选排序" :model-value="status.english_high_frequency?'common':'original'" :options="[{label:'高频优先',value:'common'},{label:'原始词典',value:'original'}]" :disabled="busy||status.english_common_only" @update:model-value="save('english_high_frequency',$event==='common')"/></div><div class="setting"><span class="field-label">仅常用词补全<HelpTip text="只显示高频层的补全及原始输入；关闭可查看完整扩展词库。"/></span><CreeSwitch label="仅常用词补全" :model-value="status.english_common_only" :disabled="busy" @update:model-value="save('english_common_only',$event)"/></div></template></div>
<h2 class="section-label">中文输入</h2><div class="panel">
<div class="setting"><span class="field-label">常用词排序<HelpTip text="优先保留原生学习与上下文首候选，适度提升常见字词；关闭后不应用 Cree 常用词补丁，表情与数学符号仍独立。"/></span><CreeSwitch label="常用词排序" :model-value="status?.chinese_rank??true" :disabled="!isNative||busy||!status" @update:model-value="save('chinese_rank',$event)"/></div>
</div>
<h2 class="section-label">表情</h2><div class="panel">
<div class="setting"><span class="field-label">Emoji 表情<HelpTip text="控制 Cree 新增表情候选；万象原有表情功能独立。"/></span><CreeSwitch label="Emoji 表情" :model-value="status?.cree_emoji??true" :disabled="!isNative||busy||!status" @update:model-value="save('cree_emoji',$event)"/></div>
<div class="setting"><span>颜文字</span><CreeSwitch label="颜文字" :model-value="status?.cree_kaomoji??true" :disabled="!isNative||busy||!status" @update:model-value="save('cree_kaomoji',$event)"/></div>
<div class="setting"><span>额外候选数量</span><CreeSelect label="额外候选数量" :model-value="status?.cree_extra_count??2" :options="[{label:'1 个',value:1},{label:'2 个',value:2}]" :disabled="!isNative||busy||!status" @update:model-value="save('cree_extra_count',Number($event))"/></div>
</div>
<h2 class="section-label">兼容性</h2><div class="panel"><div class="setting"><span class="field-label">Typora 行内预编辑<HelpTip text="多行上屏异常时可尝试关闭，不影响其他应用。"/></span><CreeSwitch :model-value="status?.typora_inline??true" label="Typora 行内预编辑" :disabled="!isNative||busy||!status" @update:model-value="save('typora_inline',$event)"/></div></div>
<h2 class="section-label">快捷键</h2><div class="panel"><div v-for="item in keys" :key="item.name" class="setting"><span>{{item.name}}</span><span class="keycaps"><kbd v-for="key in item.keys" :key="key">{{key}}</kbd></span></div></div></section></template>