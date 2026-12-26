<script setup lang="ts">
import {ref} from 'vue'
import {Check,ChevronDown,X} from 'lucide-vue-next'
import CreeSelect from './CreeSelect.vue'
import HelpTip from './HelpTip.vue'
import {busy} from '../services/native'
export type Draft={english:boolean,punctuation:string,preedit:string,completion:string,theme:string}
const draft=defineModel<Draft>({required:true})
defineProps<{disabled?:boolean}>()
defineEmits<{save:[],cancel:[]}>()
const more=ref(false)
const inherit={label:'跟随全局',value:'default'}
const punctuation=[inherit,{label:'中文标点',value:'chinese'},{label:'英文标点',value:'english'}]
const preedit=[inherit,{label:'行内预编辑',value:'inline'},{label:'独立候选窗',value:'external'}]
const completion=[inherit,{label:'启用',value:'on'},{label:'关闭',value:'off'}]
const theme=[inherit,{label:'浅色',value:'cree_light'},{label:'深色',value:'cree_dark'},{label:'自定义',value:'cree_custom'}]
</script>
<template>
 <div class="fields">
  <div class="setting">
   <span>初始语言</span>
   <div class="segment" role="group" aria-label="初始语言">
    <button v-for="lang in [false,true]" :key="String(lang)" :disabled="busy" :aria-pressed="draft.english===lang" :class="{selected:draft.english===lang}" @click="draft.english=lang">{{lang?'英文':'中文'}}</button>
   </div>
  </div>
  <div class="setting">
   <span class="field-label">中文时的标点<HelpTip text="只影响中文输入时的默认标点。Ctrl + Shift + 3 可在当前会话中切换。"/></span>
   <CreeSelect label="中文时的标点" :model-value="draft.punctuation" :options="punctuation" :disabled="busy" @update:model-value="draft.punctuation=String($event)"/>
  </div>
  <button type="button" class="setting section-toggle" :aria-expanded="more" @click="more=!more">
   更多设置<ChevronDown :size="16" :class="{flipped:more}"/>
  </button>
  <template v-if="more">
   <div class="setting"><span>预编辑模式</span><CreeSelect label="预编辑模式" :model-value="draft.preedit" :options="preedit" :disabled="busy" @update:model-value="draft.preedit=String($event)"/></div>
   <div class="setting"><span>英文补全</span><CreeSelect label="英文补全" :model-value="draft.completion" :options="completion" :disabled="busy" @update:model-value="draft.completion=String($event)"/></div>
   <div class="setting"><span>候选主题</span><CreeSelect label="候选主题" :model-value="draft.theme" :options="theme" :disabled="busy" @update:model-value="draft.theme=String($event)"/></div>
  </template>
 </div>
 <div class="row-actions editor-actions">
  <button class="icon-button" title="取消" aria-label="取消" :disabled="busy" @click="$emit('cancel')"><X :size="18"/></button>
  <button class="primary" :disabled="busy||disabled" @click="$emit('save')"><Check :size="16"/>保存</button>
 </div>
</template>
<style scoped>
.fields .setting{min-height:54px;padding-block:7px;font-size:14px}
.fields .setting:last-child{border-bottom:0}
.fields .segment,.fields .cree-select{flex-basis:158px;width:158px;max-width:100%}
.editor-actions{justify-content:flex-end;gap:10px;margin-top:12px}
@media(max-width:610px){.fields .setting{flex-wrap:wrap;gap:6px}.fields .segment,.fields .cree-select{flex-basis:142px;width:142px}}
</style>
