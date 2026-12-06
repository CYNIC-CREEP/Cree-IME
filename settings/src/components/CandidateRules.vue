<script setup lang="ts">
import {ref,onMounted} from 'vue'
import {invoke} from '@tauri-apps/api/core'
import {act,busy,isNative} from '../services/native'
import HelpTip from '../components/HelpTip.vue'
import CreeSelect from '../components/CreeSelect.vue'
type Rule={code:string,text:string,action:string}
const rows=ref<Rule[]>([])
const code=ref(''),text=ref(''),action=ref('hide')
const loaded=ref(false),loading=ref(false),message=ref('')
const options=[{value:'hide',label:'隐藏'},{value:'top',label:'置顶'},{value:'up',label:'提高优先级'},{value:'down',label:'降低优先级'}]
async function load(){
 if(!isNative||loading.value)return
 loading.value=true
 try{rows.value=await invoke<Rule[]>('read_candidate_rules');loaded.value=true;message.value=''}
 catch(e){loaded.value=false;message.value=String(e)}
 finally{loading.value=false}
}
onMounted(load)
async function save(next:Rule[]){
 if(!loaded.value||busy.value)return
 if(await act('save_candidate_rules',{rows:next},'规则已保存，请应用部署'))await load()
}
async function add(){
 const k=code.value.trim().toLowerCase(),w=text.value.trim()
 if(!/^[a-z]{1,64}$/.test(k)||!w){message.value='请输入有效的拼音编码及候选文字';return}
 await save([...rows.value.filter(r=>r.code!==k||r.text!==w),{code:k,text:w,action:action.value}])
}
async function remove(r:Rule){await save(rows.value.filter(x=>x.code!==r.code||x.text!==r.text))}
</script>
<template>
<h2 class="section-label">候选调频</h2>
<div class="panel phrase-edit">
 <div class="field-label">显示规则<HelpTip text="仅调整中文全拼同一编码下的候选显示。隐藏不删除词库或学习记录；恢复默认后仍遵循自动候选治理。置顶、提高及降低在前48个候选内生效。保存后点击应用。"/></div>
 <input v-model="code" placeholder="编码，例如 mor" maxlength="64" :disabled="!loaded||busy"/>
 <input v-model="text" placeholder="候选文字，例如 mor" maxlength="128" :disabled="!loaded||busy"/>
 <div class="row-actions">
  <CreeSelect label="调频行为" :model-value="action" :options="options" :disabled="!loaded||busy" @update:model-value="action=String($event)"/>
  <button class="primary" :disabled="!loaded||busy||!code.trim()||!text.trim()" @click="add">保存</button>
 </div>
 <small v-if="message" role="alert">{{message}}</small>
 <div v-for="r in rows" :key="r.code+'\t'+r.text" class="setting">
  <div><div>{{r.text}}</div><small>{{r.code}} · {{options.find(x=>x.value===r.action)?.label}}</small></div>
  <button class="primary" :disabled="busy||!loaded" @click="remove(r)">恢复默认</button>
 </div>
 <small v-if="loaded&&!rows.length">没有自定义显示规则</small>
</div>
</template>
