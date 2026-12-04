import {invoke} from '@tauri-apps/api/core'
import phrases from '../../../presets/phrases.json'
import {ref} from 'vue'
export type Status={installed:boolean,horizontal:boolean,page_size:number,rules:Record<string,boolean>,user_dir:string}
export const isNative='__TAURI_INTERNALS__' in window
export type Phrase={group:string,code:string,value:string,rime_text:string,weight:number,status:string}
export const catalog=phrases as Phrase[]
export const livePhrases=ref<Phrase[]>(catalog)
export async function refreshPhrases(){
 if(!isNative)return
 try{const rows=await invoke<{code:string,rime_text:string,weight:string}[]>('read_phrases')
 livePhrases.value=rows.map(r=>{const original=catalog.find(p=>p.code===r.code&&p.rime_text===r.rime_text);return original?{...original,weight:Number(r.weight)}:{group:'自定义／上游',code:r.code,value:r.rime_text,rime_text:r.rime_text,weight:Number(r.weight),status:'原始词典内容'}})
 }catch(e){error.value=String(e)}
}
export const status=ref<Status|null>(null)
export const error=ref('')
export const busy=ref(false)
export const notice=ref('')
export async function refresh(){if(!isNative){status.value={installed:false,horizontal:true,page_size:6,rules:{},user_dir:''};return}try{status.value=await invoke<Status>('read_status');error.value=''}catch(e){error.value=String(e)}}
export async function act(command:string,args:Record<string,unknown>={},message='已完成'){if(!isNative||busy.value)return;busy.value=true;error.value='';notice.value='';try{await invoke(command,args);notice.value=message;await refresh()}catch(e){error.value=String(e)}finally{busy.value=false}}
