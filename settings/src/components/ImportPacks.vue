<script setup lang="ts">
import {ref,onMounted,watch} from 'vue'
import {Plus,Upload,Trash2,X,Check} from 'lucide-vue-next'
import {invoke} from '@tauri-apps/api/core'
import {isNative,busy,notice,error} from '../services/native'
import CreeSwitch from './CreeSwitch.vue'
type Pack={id:number,name:string,enabled:boolean,priority:number,count:number}
type CheckResult={added:number,duplicates:number,total:number,converted:number,ambiguous:number,examples:string[]}
const packs=ref<Pack[]>([]),editing=ref(false),name=ref(''),text=ref(''),checked=ref<CheckResult|null>(null),remove=ref<Pack|null>(null),loading=ref(false)
watch(text,()=>checked.value=null)
async function load(){if(!isNative)return;loading.value=true;try{packs.value=await invoke<Pack[]>('list_packs')}catch(e){error.value=String(e)}finally{loading.value=false}}
onMounted(load)
async function pick(){try{const v=await invoke<string|null>('read_import');if(v!==null){text.value=v;name.value='';editing.value=true}}catch(e){error.value=String(e)}}
async function save(){if(busy.value)return;busy.value=true;try{if(!checked.value){checked.value=await invoke<CheckResult>('inspect_pack',{text:text.value});return}packs.value=await invoke<Pack[]>('import_pack',{name:name.value,text:text.value});editing.value=false;text.value='';name.value='';notice.value='已导入，请应用部署'}catch(e){error.value=String(e)}finally{busy.value=false}}
async function change(p:Pack,enabled:boolean,priority:number){if(busy.value)return;busy.value=true;try{packs.value=await invoke<Pack[]>('update_pack',{id:p.id,enabled,priority});notice.value='已保存，请应用部署'}catch(e){error.value=String(e)}finally{busy.value=false}}
async function del(){if(!remove.value||busy.value)return;busy.value=true;try{packs.value=await invoke<Pack[]>('delete_pack',{id:remove.value.id});remove.value=null;notice.value='已删除，请应用部署'}catch(e){error.value=String(e)}finally{busy.value=false}}
</script>
<template><div class="page-heading personal-heading"><small>独立词库</small><div class="row-actions"><button class="icon-button" title="导入文件" :disabled="!isNative||busy" @click="pick"><Upload :size="18"/></button><button class="icon-button" title="新建词库" :disabled="!isNative||busy" @click="editing=true"><Plus/></button></div></div>
<div v-if="editing" class="panel phrase-edit"><input v-model="name" maxlength="60" placeholder="词库名称" :disabled="busy"/><textarea v-model="text" rows="5" :disabled="busy" placeholder="UTF-8 YAML / TSV / TXT"/><template v-if="checked"><small>{{checked.added}} 条 · {{checked.duplicates}} 条重复 · {{checked.converted}} 条编码转换</small><small v-if="checked.ambiguous" class="danger">{{checked.ambiguous}} 个多音字需核对</small><small v-for="sample in checked.examples" :key="sample">{{sample}}</small></template><div class="row-actions"><button class="primary" :disabled="busy||!name.trim()||!text.trim()" @click="save"><Check :size="16"/>{{checked?'确认导入':'校验'}}</button><button class="icon-button" title="取消" @click="editing=false"><X/></button></div></div>
<div v-if="remove" class="panel confirm-row"><span>删除 {{remove.name}}？</span><button class="primary" :disabled="busy" @click="del">删除</button><button @click="remove=null">取消</button></div>
<div class="panel"><div v-for="p in packs" :key="p.id" class="setting"><div class="rule-name"><strong>{{p.name}}</strong><small>{{p.count}} 条</small></div><div class="row-actions"><select :value="p.priority" :disabled="busy" aria-label="词库权重倍数" title="词库权重倍数" @change="change(p,p.enabled,Number(($event.target as HTMLSelectElement).value))"><option v-for="n in 5" :key="n" :value="n">{{n}}×</option></select><CreeSwitch :label="p.name" :model-value="p.enabled" :disabled="busy" @update:model-value="change(p,$event,p.priority)"/><button class="icon-button" title="删除词库" :disabled="busy" @click="remove=p"><Trash2 :size="16"/></button></div></div><p v-if="!packs.length" class="empty">{{loading?'读取中…':'暂无导入词库'}}</p></div><small>独立词库启用及权重修改后，点击应用生效。原个人词库不受影响。</small></template>
