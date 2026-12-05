import {invoke} from '@tauri-apps/api/core'
import phrases from '../../../presets/phrases.json'
import {ref} from 'vue'
export type Status={installed:boolean,horizontal:boolean,page_size:number,font_point:number,corner_radius:number,font_face:string,label_font_face:string,comment_font_face:string,label_font_point:number,comment_font_point:number,round_corner:number,candidate_spacing:number,margin_x:number,margin_y:number,shadow_radius:number,shift_l:string,shift_r:string,global_ascii:boolean,english_completion:boolean,english_high_frequency:boolean,english_common_only:boolean,chinese_rank:boolean,cree_emoji:boolean,cree_kaomoji:boolean,cree_extra_count:number,typora_inline:boolean,rules:Record<string,boolean>,user_dir:string}
export const isNative='__TAURI_INTERNALS__' in window
export type Phrase={group:string,code:string,value:string,rime_text:string,weight:number,status:string}
export const catalog=phrases as Phrase[]
export const livePhrases=ref<Phrase[]>(catalog)
export async function refreshPhrases(){
 if(!isNative)return
 try{const rows=await invoke<{code:string,rime_text:string,weight:string,group?:string|null}[]>('read_phrases')
 livePhrases.value=rows.map(r=>{const original=catalog.find(p=>p.code===r.code&&p.rime_text===r.rime_text);return original?{...original,group:r.group??original.group,weight:Number(r.weight)}:{group:r.group??'自定义／上游',code:r.code,value:r.rime_text,rime_text:r.rime_text,weight:Number(r.weight),status:'原始词典内容'}})
 }catch(e){error.value=String(e)}
}
export const status=ref<Status|null>(null)
export const error=ref('')
export const busy=ref(false)
export const notice=ref('')
export const busyMessage=ref('正在处理…')
export async function refresh(){if(!isNative){status.value={installed:false,horizontal:true,page_size:6,font_point:13,corner_radius:14,font_face:'Microsoft YaHei UI',label_font_face:'Segoe UI',comment_font_face:'Microsoft YaHei UI',label_font_point:10,comment_font_point:10,round_corner:8,candidate_spacing:14,margin_x:10,margin_y:8,shadow_radius:8,shift_l:'commit_code',shift_r:'inline_ascii',global_ascii:false,english_completion:false,english_high_frequency:true,english_common_only:false,chinese_rank:true,cree_emoji:true,cree_kaomoji:true,cree_extra_count:2,typora_inline:true,rules:{},user_dir:''};return}try{status.value=await invoke<Status>('read_status');error.value=''}catch(e){error.value=String(e)}}
export async function act(command:string,args:Record<string,unknown>={},message='已完成'){if(!isNative||busy.value)return false;busy.value=true;busyMessage.value=command==='deploy'||command==='deploy_full'?'正在修改配置中':'正在处理…';error.value='';notice.value='';const deployment=command==='deploy'||command==='deploy_full';let timer:ReturnType<typeof setInterval>|undefined;let active=true;if(deployment)timer=setInterval(async()=>{try{const p=await invoke<string>('deployment_progress');if(active&&busy.value)busyMessage.value=p}catch{}},300);try{const result=await invoke(command,args);await refresh();if(error.value)return false;notice.value=(command==='deploy'||command==='deploy_full')&&typeof result==='string'?result:message;return true}catch(e){error.value=String(e);return false}finally{active=false;clearInterval(timer);busy.value=false}}
